require 'json'

rates = File.readlines(ARGV.fetch(0)).map(&:split).group_by(&:first).transform_values do |samples|
  samples.map { |_, rps| Float(rps) }.sort.fetch(1)
end
score = Math.exp(rates.values.sum { |rps| Math.log(rps) } / rates.size)
history = File.readlines('.auto/log.jsonl').map { |line| JSON.parse(line) }
segment = history.drop((history.rindex { |run| run['type'] == 'config' } || -1) + 1)
best = segment.reverse.find { |run| run['status'] == 'keep' }
rates.each { |app, rps| puts "METRIC #{app}=#{rps}" }
puts "METRIC raw_rps=#{score.round(2)}"
if best && (score < best.fetch('metric') * 1.02 || rates.any? { |app, rps| rps < best.fetch('metrics').fetch(app) * 0.97 })
  puts "Below the ratchet: need +2% combined and no workload below -3%."
  score = best.fetch('metric')
end
puts "METRIC combined_rps=#{score.round(2)}"
