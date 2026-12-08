# frozen_string_literal: true

require_relative "helper"
require "open3"
require "tmpdir"

# The scripts under .agents/skills/ enforce the release and security-triage
# rules, so that the skills don't have to state them.
class TestSkillScripts < PumaTest
  SKILLS = File.expand_path("../.agents/skills", __dir__)
  RELEASE_CHECK = File.join(SKILLS, "releasing-puma/scripts/release-check")
  RELEASE_PRS = File.join(SKILLS, "releasing-puma/scripts/release-prs")
  PUBLISH_LINT = File.join(SKILLS, "security-triage/scripts/publish-lint")

  HISTORY = <<~MD
    ## 9.1.0 / 2026-01-01

    * Features
      * Old feature ([#10])

    ## Master

    [#10]:https://github.com/puma/puma/pull/10     "PR by Old Author, merged 2026-01-01"
  MD

  SECTION = <<~MD
    ## 9.1.1 / 2026-02-01

    * Bugfixes
      * Fix the thing ([#12])

  MD

  LINK = %([#12]:https://github.com/puma/puma/pull/12     "PR by Test Author, merged 2026-01-15"\n)

  def setup
    skip_unless :mri
    @dir = Dir.mktmpdir("puma-release")
    git "init", "-q", "-b", "main"
    write "lib/puma/const.rb", const("9.1.0")
    write "History.md", HISTORY
    commit "Release v9.1.0"
    git "tag", "v9.1.0"
    write "test/test_thing.rb", "# test"
    commit "Test the thing (#11)"
    write "lib/puma/thing.rb", "# fix"
    commit "Fix the thing (#12)"
    git "branch", "base"
  end

  def teardown
    FileUtils.remove_entry(@dir) if @dir
  end

  def test_release_check_passes_a_well_formed_release
    release

    out, status = release_check
    assert status.success?, out
  end

  def test_release_check_wants_the_section_first
    release history: HISTORY.sub("## Master", "#{SECTION}## Master").sub("[#10]:", "#{LINK}[#10]:")

    assert_match "must be the first section", release_check.first
  end

  def test_release_check_wants_groups_in_order
    release section: SECTION.sub("* Bugfixes", "* Performance\n  * Faster ([#12])\n\n* Bugfixes")

    assert_match "must be in the order", release_check.first
  end

  def test_release_check_rejects_unknown_groups
    release section: SECTION.sub("* Bugfixes", "* Fixes")

    assert_match "Unknown groups", release_check.first
  end

  def test_release_check_wants_a_ghsa_link_on_security_lines
    release section: SECTION.sub("* Bugfixes", "* Security")

    assert_match "Security (Hardening)", release_check.first
  end

  def test_release_check_warns_about_uncited_code_prs
    release section: SECTION.sub("([#12])", "([#10])"), link: ""

    out, status = release_check
    assert status.success?, out
    assert_match "not cited: #12", out
  end

  def test_release_check_rejects_test_only_prs
    release section: SECTION.sub("([#12])", "([#12], [#11])"),
      link: %(#{LINK}[#11]:https://github.com/puma/puma/pull/11     "PR by Test Author, merged 2026-01-15"\n)

    assert_match "only touch tests, CI or docs: #11", release_check.first
  end

  def test_release_check_verifies_link_definitions
    release link: LINK.sub("Test Author", "@someone")

    assert_match "[#12] is by Test Author, merged 2026-01-15", release_check.first
  end

  def test_release_check_wants_new_link_definitions_on_top
    release history: SECTION + HISTORY + LINK

    assert_match "directly above the existing ones", release_check.first
  end

  def test_release_check_wants_one_release_commit_with_only_release_files
    write "lib/puma/extra.rb", "# extra"
    release

    assert_match "The release commit changes only", release_check.first
  end

  def test_release_prs_lists_code_prs_as_link_definitions
    out, _err, status = Open3.capture3(RELEASE_PRS, "v9.1.0", chdir: @dir)

    assert status.success?
    assert_equal LINK, out
  end

  PERF_REPORT = <<~MD
    | Workload | Base RPS | Head RPS | RPS Δ | Base P50 | Head P50 | Base P99 | Head P99 | P99 Δ |
    | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
    | hello | 1000 | 1010 | +1.0% | 1.00 ms | 1.00 ms | 2.00 ms | 2.10 ms | +5.0% |
    | long_tail 1x † | 1000 | 500 | **-50.0% (regression)** | 1.00 ms | 1.00 ms | 2.00 ms | 2.00 ms | +0.0% |
  MD

  def test_perf_gate_blocks_a_25_percent_regression_and_calls_out_gains
    out, status = perf_gate(PERF_REPORT)
    assert status.success?, out

    out, status = perf_gate(PERF_REPORT.sub("+5.0%", "**+25.0% (regression)**"))
    refute status.success?
    assert_match "BLOCKER: hello: P99 +25.0%", out

    out, status = perf_gate(PERF_REPORT.sub("+1.0%", "**+25.1%**").sub("+5.0%", "**-26.0%**"))
    assert status.success?, out
    assert_match "RELEASE NOTES: hello: RPS +25.1%", out
    assert_match "RELEASE NOTES: hello: P99 -26.0%", out
  end

  ADVISORY = <<~MD
    # PROXY protocol v1 parser allows remote memory exhaustion

    Affected versions: <7.2.1, <8.0.2
    CVSS: CVSS:4.0/AV:N/AC:L/AT:N/PR:N/UI:N/VC:N/VI:N/VA:H/SC:N/SI:N/SA:N
    CWE: CWE-770

    ### Impact

    Clients can exhaust memory when `set_remote_address proxy_protocol: :v1` is on.

    <details>
    <summary>Technical details</summary>

    Puma reads incoming bytes into a buffer.

    </details>

    #### What configurations are affected

    The default config is not affected.

    ### Patches

    Users should upgrade to versions 7.2.1 or 8.0.2.

    ### Workarounds

    No known workarounds.

    ### References

    The PROXY protocol spec.

    ### Acknowledgements

    @reporter
  MD

  def test_publish_lint_accepts_a_well_formed_advisory
    out, status = publish_lint("advisory", ADVISORY)
    assert status.success?, out
  end

  def test_publish_lint_rejects_advisory_mistakes
    {
      "leave out \"Puma\"" => ADVISORY.sub("# PROXY", "# Puma PROXY"),
      "not just a vulnerability class" => ADVISORY.sub(/\A# .*$/, "# HTTP request smuggling vulnerability"),
      "sentence case" => ADVISORY.sub(/\A# .*$/, "# Parser Allows Remote Memory Exhaustion"),
      "Missing sections: Workarounds" => ADVISORY.sub("### Workarounds\n\nNo known workarounds.\n\n", ""),
      "Sections must be in the order" => ADVISORY.sub("### Patches", "### References").sub(/### References\n\nThe PROXY/, "### Patches\n\nThe PROXY"),
      "followed by a blank line" => ADVISORY.sub("</summary>\n\n", "</summary>\n"),
      "What configurations are affected" => ADVISORY.sub("#### What configurations are affected\n", ""),
      "default config" => ADVISORY.sub("The default config is not affected.", "Some configs."),
      "name the patched versions" => ADVISORY.sub("versions 7.2.1 or 8.0.2", "the latest"),
      "patched version of each supported major" => ADVISORY.sub("<7.2.1, <8.0.2", ">= 6.0.0, < 8.0.2"),
      "4.0 vector" => ADVISORY.sub("CVSS:4.0", "CVSS:3.1"),
      "GitHub handle" => ADVISORY.sub("@reporter", "A researcher"),
      "marketing words" => ADVISORY.sub("Clients can", "A critical flaw means clients can"),
    }.each do |message, text|
      out, status = publish_lint("advisory", text)
      refute status.success?, message
      assert_match message, out
    end
  end

  PUBLIC_BUG = <<~MD
    Puma 8.1.4 prints the whole `key_pem` value when the key doesn't match the certificate.

    ```ruby
    ssl_bind "0.0.0.0", 9292, cert_pem: cert, key_pem: other_key
    ```

    Expected: the error names the parameter.
  MD

  def test_publish_lint_keeps_security_out_of_public_bugs
    out, status = publish_lint("public-bug", PUBLIC_BUG)
    assert status.success?, out

    ["Found during security triage.", "See GHSA-aaaa-bbbb-cccc.", "An attacker could read it.", "Thanks to the reporter."].each do |line|
      out, status = publish_lint("public-bug", PUBLIC_BUG + line)
      refute status.success?, line
      assert_match "line 8", out
    end
  end

  private

  def const(version)
    %(PUMA_VERSION = VERSION = "#{version}"\nCODE_NAME = "Test Name"\n)
  end

  def release(section: SECTION, link: LINK, history: nil)
    write "lib/puma/const.rb", const("9.1.1")
    write "History.md", history || (section + HISTORY.sub("[#10]:", "#{link}[#10]:"))
    commit "Release v9.1.1"
  end

  def release_check
    Open3.capture2e(RELEASE_CHECK, "9.1.1", "base", chdir: @dir)
  end

  def perf_gate(report)
    lint(report, File.join(SKILLS, "releasing-puma/scripts/perf-gate"))
  end

  def publish_lint(kind, text)
    lint(text, PUBLISH_LINT, kind)
  end

  def lint(text, *command)
    path = File.join(Dir.mktmpdir("puma-lint"), "draft.md")
    File.write(path, text)
    Open3.capture2e(*command, path)
  ensure
    FileUtils.remove_entry(File.dirname(path))
  end

  def write(path, content)
    FileUtils.mkdir_p(File.join(@dir, File.dirname(path)))
    File.write(File.join(@dir, path), content)
  end

  def commit(subject)
    git "add", "-A"
    git "-c", "user.name=Test Author", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false",
      "commit", "-q", "-m", subject, env: { "GIT_COMMITTER_DATE" => "2026-01-15T12:00:00Z", "GIT_AUTHOR_DATE" => "2026-01-15T12:00:00Z" }
  end

  def git(*args, env: {})
    out, status = Open3.capture2e(env, "git", *args, chdir: @dir)
    raise "git #{args.join(" ")} failed: #{out}" unless status.success?
  end
end
