module Puma
  # Waits for client sockets to become ready or reach their deadlines. The
  # callback returns true to release a client, or false to keep watching it.
  class Reactor
    attr_accessor :reactor_max

    def initialize(backend, &block)
      require 'nio'
      @selector = NIO::Selector.new(backend == :auto ? nil : backend)
      @wakeup = block
      @pending = Queue.new
      @clients = []
      @monitors = []
      @reactor_max = 0
    end

    def reactor_size
      @clients.size
    end

    # Queue a client for registration. Returns false if shutdown has begun.
    def add(client)
      @pending << client
      signal
      true
    rescue ClosedQueueError
      false
    end

    def run(background=true)
      if background
        @thread = Thread.new do
          Puma.set_thread_name 'reactor'
          select_loop
        end
      else
        select_loop
      end
    end

    # Stop accepting clients and wake the remaining clients before returning.
    def shutdown
      @pending.close
      signal
      @thread&.join
    end

    private

    def signal
      @selector.wakeup
    rescue IOError
      raise unless @pending.closed?
    end

    def select_loop
      register_pending if @clients.empty?
      until @pending.closed?
        while (first = @clients.first) && (timeout = first.timeout).zero?
          wakeup(@monitors.first)
          break if @clients.first.equal?(first)
        end
        @selector.select(first && timeout) { |monitor| wakeup(monitor) }
        register_pending
      end

      register_pending
      while (client = @clients.pop)
        @monitors.pop
        @selector.deregister(client.to_io)
        notify(client)
      end
      @selector.close
    end

    def register_pending
      @pending.size.times do
        client = @pending.pop
        next unless client.io_ok?
        begin
          monitor = @selector.register(client.to_io, client.write_pending? ? :w : :r)
        rescue IOError, SystemCallError, ArgumentError => e
          warn "Reactor could not register client: #{e}"
          next
        end

        sift_up(client, monitor, @clients.size)
        @reactor_max = @clients.size if @clients.size > @reactor_max
      end
    end

    def notify(client)
      @wakeup.call(client)
    rescue StandardError => e
      warn "Reactor client callback: #{e.full_message}"
      false
    end

    def wakeup(monitor)
      index = monitor.value
      client = @clients[index]
      deadline = client.timeout_at
      if notify(client)
        @selector.deregister(client.to_io)
        last = @clients.pop
        last_monitor = @monitors.pop
        reposition(last, last_monitor, index) unless last_monitor.equal?(monitor)
      else
        interest = client.write_pending? ? :w : :r
        monitor.interests = interest unless monitor.interests == interest
        reposition(client, monitor, index) unless deadline == client.timeout_at
      end
    end

    def reposition(client, monitor, index)
      if index > 0 && client.timeout_at < @clients[(index - 1) / 2].timeout_at
        sift_up(client, monitor, index)
      else
        sift_down(client, monitor, index)
      end
    end

    def place(client, monitor, index)
      @clients[index] = client
      @monitors[index] = monitor
      monitor.value = index
    end

    def sift_up(client, monitor, index)
      deadline = client.timeout_at
      while index > 0
        parent = (index - 1) / 2
        other = @clients[parent]
        break if other.timeout_at <= deadline
        place(other, @monitors[parent], index)
        index = parent
      end
      place(client, monitor, index)
    end

    def sift_down(client, monitor, index)
      deadline = client.timeout_at
      while (left = 2 * index + 1) < @clients.size
        right = left + 1
        child = right < @clients.size && @clients[right].timeout_at < @clients[left].timeout_at ? right : left
        other = @clients[child]
        break if deadline <= other.timeout_at
        place(other, @monitors[child], index)
        index = child
      end
      place(client, monitor, index)
    end
  end
end
