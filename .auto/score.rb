require 'json'

samples = File.readlines(ARGV.fetch(0)).map(&:split)
indices = samples.group_by(&:first).transform_values do |rows|
  ratios = rows.group_by { |_, pair, _, _| pair }.values.map do |pair|
    stock, candidate = pair.sort_by { |_, _, side, _| side }.map { |row| Float(row.last) }
    100 * candidate / stock
  end.sort
  (ratios.fetch(1) + ratios.fetch(2)) / 2
end
holdout = indices.delete('ci_select')
puts "METRIC holdout_chunked=#{holdout.round(3)}" if holdout
score = Math.exp(indices.values.sum { |index| Math.log(index) } / indices.size)
history = File.readlines('.auto/log.jsonl').map { |line| JSON.parse(line) }
segment = history.drop(history.rindex { |run| run['type'] == 'config' } + 1)
best = segment.reverse.find { |run| run['status'] == 'keep' }
indices.each { |app, index| puts "METRIC #{app}=#{index.round(3)}" }
puts "METRIC raw_index=#{score.round(3)}"
if best && (score < [best.fetch('metric'), 100].max * 1.02 || indices.any? { |app, index| index < [best.fetch('metrics').fetch(app), 100].max * 0.97 })
  puts 'Below the ratchet: need +2% combined and no workload below -3%.'
  score = best.fetch('metric')
end
puts "METRIC paired_index=#{score.round(3)}"
