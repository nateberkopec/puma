# frozen_string_literal: true

require_relative "helper"
require "puma/configuration"

# Keeps prose honest: what the Markdown files say about the repo must be true.
class TestDocs < PumaTest
  ROOT = File.expand_path("..", __dir__)
  # Paths that only exist on a contributor's machine, or are examples.
  PLACEHOLDER = /[<>*$~{]|\A\/|X\.|X-Y|vX|NNNN|path\/to|\Atmp\//
  ROOT_DIRS = %w[lib ext bin test docs tools benchmarks governance .github .agents .config cops].freeze

  def setup
    @tracked = Dir.chdir(ROOT) { `git ls-files -z`.split("\0") }
    skip "not a git checkout" if @tracked.empty?
    @markdown = @tracked.grep(/\.md\z/).reject { |f| File.symlink?(File.join(ROOT, f)) } - ["History.md"]
  end

  def test_relative_links_resolve
    broken = @markdown.flat_map do |file|
      read(file).scan(/\]\(([^)\s]+)\)/).flatten.filter_map do |target|
        next if target.match?(/\A(?:[a-z][a-z0-9+.-]*:|#|\.\.\/blob\/)/i) || !target.match?(/[.\/]/)

        path = File.expand_path(target.sub(/#.*\z/, ""), File.dirname(File.join(ROOT, file)))
        "#{file}: #{target}" unless File.exist?(path)
      end
    end

    assert_empty broken, "Markdown links to files that don't exist"
  end

  def test_backticked_repo_paths_exist
    missing = @markdown.flat_map do |file|
      read(file).scan(/`([^`\s]+)`/).flatten.uniq.filter_map do |path|
        next unless path.start_with?(*ROOT_DIRS.map { |d| "#{d}/" })
        next if path.match?(PLACEHOLDER)

        path = path.sub(/[:#].*\z/, "").chomp("/")
        "#{file}: #{path}" unless File.exist?(File.join(ROOT, path))
      end
    end

    assert_empty missing, "Markdown names repo paths that don't exist"
  end

  def test_skills_declare_name_and_description
    skills = @tracked.grep(%r{\A\.agents/skills/[^/]+/SKILL\.md\z})
    skip "no skills" if skills.empty?

    skills.each do |file|
      front = read(file)[/\A---\n(.*?)\n---\n/m, 1].to_s
      assert_equal File.basename(File.dirname(file)), front[/^name: (.+)$/, 1], "#{file}: name must match its directory"
      assert_operator front[/^description: (.+)$/, 1].to_s.size, :>, 20, "#{file}: needs a description"
    end
  end

  def test_skill_scripts_are_executable_and_documented
    scripts = @tracked.grep(%r{\A\.agents/skills/[^/]+/scripts/[^/.]+\z}) - @tracked.grep(/Dockerfile\z/)

    scripts.each do |file|
      assert File.executable?(File.join(ROOT, file)), "#{file} must be executable"
      assert_match(/usage:|\A#!.*\n#/, read(file), "#{file} must print usage or open with a comment that says what it does")
    end
  end

  def test_architecture_doc_matches_defaults
    doc = read("docs/architecture.md")
    defaults = Puma::Configuration::DEFAULTS

    backlog = doc[/socket backlog is configured with a default of (\d+)/, 1]
    assert_includes read("lib/puma/binder.rb"), "backlog=#{backlog})", "docs/architecture.md gives the wrong default backlog"
    assert_equal true, defaults[:queue_requests]
    assert_includes doc, "`queue_requests` option is `true` by default"
    %w[wait_for_less_busy_worker queue_requests puma.request_body_wait].each do |name|
      assert_includes doc, name
      assert Dir[File.join(ROOT, "lib/puma/**/*.rb")].any? { |f| File.read(f).include?(name) }, "#{name} is documented but not in lib/"
    end
  end

  private

  def read(file)
    File.read(File.join(ROOT, file), encoding: "UTF-8")
  end
end
