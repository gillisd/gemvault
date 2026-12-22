# PR #35 Second-Review Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve every issue and suggestion from the second review of PR #35 (branch `gem-install-cleared-sources`, tip `13ae6c7`).

**Architecture:** Remove the vault source's checksum path, which no caller reaches. Test the vault source the way RubyGems 4.1.3 actually calls it. Make `rake spec:teardown` tell "podman missing" apart from "podman broken", remove containers of every build, and refuse to pass while a build remains. Correct the docs and the changelog history the first round of fixes got wrong.

**Tech Stack:** Ruby 4.0 / 3.4, RubyGems 4.1.3, Bundler 4.1.3, minitest, RSpec 3, podman 6.2.1.

**Spec:** the review findings below. Each one names the task that resolves it.

| # | Finding | Task |
|---|---------|------|
| I1 | No caller ever reaches the `checksum:` path in `download`. The CHANGELOG promises a fix nobody can hit | 1 |
| I2 | Older CHANGELOG sections carry wording that later releases rewrote. 0.1.5 and 0.2.2 also point to "see Changed" sections that are missing or unrelated | 7 |
| I3 | Teardown returns quietly when podman is installed but failing | 3 |
| I4 | Teardown leaves an untagged build behind when a container still uses it, and prune exits 0 anyway | 3 |
| I5 | Header comment in `test/rubygems_vault_through_rubygems_test.rb` | 1 |
| S1 | No host test calls `download` or `created_at` the way RubyGems does | 1 |
| S2 | The cooldown spec never checks RubyGems' warning. The `created_at` comment overstates when that warning appears | 2 |
| S3 | The matching-checksum test checks the vault against its own output | 1 (deleted with the path) |
| S4 | The older-Bundler example lost `.without("now running bundler 4.0.23")` | 5 |
| S5 | `fixture_preamble_spec.rb` tests a helper, not a command a user types | 6 |
| S6 | Teardown docs claim it always drops the cached layer | 3 |
| S7 | CLAUDE.md overstates what the toolchain spec does offline | 4 |
| S8 | "rubygems.org could not be reached" also fires on output it couldn't parse | 4 |
| S9 | The `[Unreleased]` compare link is missing, and the 0.1.3 date doesn't match its tag | 7 |

## Global Constraints

- Specs come first. Every behaviour change has a failing spec or test before its code.
- Specs and tests carry no comments.
- `it` strings and minitest names carry no commas, conjunctions, conditionals or code. Contexts start with when/with/without. Helper method names carry no conjunction or preposition.
- Do not edit `.rubocop.yml` or `.rubycritic.yml`, and add no inline exemptions.
- Integration specs run only commands a user would type.
- Container fidelity: no `ENV` or `-e` for `GEM_HOME`, `GEM_PATH` or `BUNDLE_APP_CONFIG`.
- Never write to `/tmp`; use `/workspace/tmp` or the repo's `tmp/`. Never use Ruby `sleep`. No class names ending in -er or -or.
- No git command that rewrites history. Commit per task. Do not push without the user's OK.
- Running one minitest file needs `-Ilib`: `bundle exec ruby -Ilib -Itest test/<file>`.

## Review Focus

1. **A teardown on a machine whose podman can't start** (broken `containers.conf`) must say it left the images. It must not exit quietly. Pinned in Task 3 ("when podman cannot reach its images", driven by `run` answering false).
2. **A teardown while a container still uses a build the rebuild untagged** must remove that container and the build. Pinned in Task 3 ("when the image was never built", "with containers from an untagged build").
3. **A teardown that podman reports as done but that left a build** must raise and name the build. Pinned in Task 3 ("when podman leaves a build in place").
4. **`gem update --cooldown` against a vault** must show RubyGems' "does not provide gem publish times" warning, not hide that the cooldown skipped the vault. Pinned in Task 2.
5. **A RubyGems that changes how it calls `Gem::Source#download` or `#created_at`** must fail on the host, not only in a container. Pinned in Task 1.

---

### Task 1: Call the vault source as RubyGems 4.1.3 does, and drop the checksum path

**Files:**
- Modify: `lib/rubygems/source/vault.rb:41-55, 97-104`
- Modify: `test/rubygems_source_vault_test.rb` (remove `require "digest"` and the tests at lines 31-61)
- Modify: `test/rubygems_vault_through_rubygems_test.rb`
- Modify: `CHANGELOG.md:15-22`

**Interfaces:**
- Produces: `Gem::Source::Vault#download(spec, dir = Dir.pwd) -> String`, with no `checksum:` keyword. It is the signature from before 5aed2fe. RubyGems passes `checksum:` only from `APISpecification` (compact index, `resolver/api_specification.rb:125`). A vault's specs are `IndexSpecification`s, which call `source.download spec, dir` (`resolver/specification.rb:128`). Should a future RubyGems pass the keyword, an ArgumentError is louder than silently ignoring it.
- `#created_at(_name, _version, _suffix = nil) -> nil` is unchanged.

- [ ] **Step 1: Write the failing tests** in `test/rubygems_vault_through_rubygems_test.rb`:
  - Delete the header comment (lines 5-7).
  - Extract the `DependencyRequest` for `"alpha"` into a private helper `alpha_request`, and use it in `test_best_set_finds_gem_in_vault`.
  - Add these two tests:

```ruby
def test_resolver_spec_downloads_from_vault
  found = vault_source.dependency_resolver_set.find_all(alpha_request).max_by(&:version)
  home = @tmpdir / "home"

  assert_equal (home / "cache" / "alpha-2.0.0.gem").to_s, found.download(install_dir: home.to_s)
end

def test_created_at_for_tuple_is_unknown
  assert_nil vault_source.created_at_for_tuple(name_tuple("alpha", "2.0.0"))
end
```

In `test/rubygems_source_vault_test.rb`:
- delete `require "digest"`;
- delete `test_download_with_matching_checksum`, `test_download_with_mismatched_checksum_raises` and `test_download_with_mismatched_checksum_writes_nothing`;
- delete `test_created_at_is_unknown`, because it passes two arguments and RubyGems never does.

- [ ] **Step 2: Prove the new tests guard what they claim.**
  - Change `created_at`'s signature to `(_name, _version)` and run `bundle exec ruby -Ilib -Itest test/rubygems_vault_through_rubygems_test.rb`. Expected: `test_created_at_for_tuple_is_unknown` fails with ArgumentError (given 3, expected 2).
  - Restore the signature.
  - Change `download` to `def download(spec, dir = Dir.pwd, checksum:)`. Expected: `test_resolver_spec_downloads_from_vault` fails with ArgumentError (missing keyword).

- [ ] **Step 3: Implement in `lib/rubygems/source/vault.rb`.**
  - `download(spec, dir = Dir.pwd)` writes `bytes` straight to `dest`; there is no verification.
  - Delete `verify_checksum` and its comment.
  - Replace the comment above `created_at` with this text:

```ruby
# Gem::Source reads publish times over HTTP and asks uri.scheme first, and a
# vault's uri is a plain path. A vault records no publish times: RubyGems warns
# of that when no source in the command publishes any, and otherwise lets the
# vault's gems past a cooldown without a word.
```

- [ ] **Step 4: Rewrite CHANGELOG.md Unreleased.**
  - Delete the `checksum:` bullet (lines 21-22).
  - In the cooldown bullet, replace "A vault records no publish times, so RubyGems now warns that the source published none and holds nothing back." with: "A vault records no publish times, so its gems are never held back; RubyGems warns of that when no source in the command publishes times."

- [ ] **Step 5: Run the tests.**
  - `bundle exec ruby -Ilib -Itest test/rubygems_vault_through_rubygems_test.rb`: 4 tests, 0 failures.
  - `bundle exec ruby -Ilib -Itest test/rubygems_source_vault_test.rb`: 11 tests, 0 failures.
  - `bundle exec rubocop lib/rubygems/source/vault.rb test/`: no offenses.

- [ ] **Step 6: Commit** with the message "Test the vault source through RubyGems' own calls and drop the checksum no caller sends".

### Task 2: Show the cooldown warning a vault draws

**Files:**
- Modify: `spec/integration/gem_cooldown_spec.rb`

**Interfaces:**
- Consumes: `cooldown_run(command)` and `CooldownScenarios::OUTDATED` / `UPDATE`. They're unchanged.
- RubyGems 4.1.3 prints this warning (`rubygems/cooldown.rb:140`): `"#{source.uri} does not provide gem publish times, the cooldown period does not apply to gems from this source"`.

- [ ] **Step 1: Add one example to each of the two describes.**
  - In the OUTDATED describe:

```ruby
it "warns that the vault publishes no times" do
  expect(cooldown_run(CooldownScenarios::OUTDATED)).to succeed_showing("does not provide gem publish times")
end
```

  - Do the same in the UPDATE describe, with `CooldownScenarios::UPDATE`.

- [ ] **Step 2: Run them.**
  - Run `bundle exec rspec spec/integration/gem_cooldown_spec.rb`. Expected: 4 examples, 0 failures.
  - If the warning goes to stderr, check that `podman_run` output includes stderr (the other `succeed_showing` examples on warnings already depend on it). If it doesn't, stop and report.
  - Then prove the new examples can fail. Temporarily change the expected text to `"does not provide gem publish timez"`; expected: 2 failures. Revert.

- [ ] **Step 3: Commit** with the message "Expect the warning a cooldown gives for a vault".

### Task 3: A teardown that cannot finish says so

**Files:**
- Modify: `spec/support/shell.rb:6-11`
- Modify: `spec/shell_spec.rb`
- Modify: `spec/support/container_image.rb:48-123`
- Modify: `spec/container_image_destroy_spec.rb`
- Modify: `Dockerfile.test:27-28`, `CLAUDE.md:209-210` (fidelity item 4), `spec/support/latest_toolchain.rb:4-5`

**Interfaces:**
- Produces: `Shell#run(*command, silent: false) -> true | false | nil`. `nil` means the command could not be executed, `false` means it ran and failed. This is `system`'s own answer: drop the `|| false`.
- Produces (private, ContainerImage):
  - `podman_state -> :missing | :unreachable | :ready`, from `run(image ls --quiet, silent: true)` answering nil, false or true;
  - `builds -> Array<String>`, the image ids from `capture(*Podman.command("images", "--quiet", "--filter", "label=built-as=<name>"))`. It covers the tagged image and every untagged one.
- Behaviour of `destroy`:
  - `:missing` returns nil quietly;
  - `:unreachable` logs the existing `unreachable_notice`;
  - `:ready` runs, in order: `remove_containers`, `remove_tagged_build if exists?`, `remove_untagged_builds`, `confirm_removed`.
- `remove_containers` lists `builds`. When the list is empty it asks for no containers. Otherwise it runs one `capture` with these arguments, then `rm -f` on whatever that returns:

  ```
  "podman", "ps", "-aq", "--filter", "ancestor=<id1>", "--filter", "ancestor=<id2>", ...
  ```

  - Repeated ancestor filters are ORed. On podman 6.2.1 this finds containers of an untagged build. A label filter on `ps` does not, because containers don't match their image's label.
  - `remove_tagged_build` no longer calls `remove_containers`.
- `confirm_removed` lists `builds` again and raises `ContainerImage::Error, "podman left builds of #{@name} in place: #{ids.join(" ")}"` unless the list is empty.
- `podman_installed?` and `podman_ready?` are deleted. The `podman --version` call goes with them.

- [ ] **Step 1: Write the failing Shell spec.**
  - Restructure `spec/shell_spec.rb` `#run` so conditions sit in contexts:
    - "with a command that succeeds" → "is true";
    - "with a command that fails" → "is false";
    - "with a command that does not exist" → "is nil", using `be_nil` (this is the new behaviour);
    - "runs the command without a shell" stays as it is.
  - Run `bundle exec rspec spec/shell_spec.rb`. Expected: 1 failure, "is nil" (got false).

- [ ] **Step 2: Make `Shell#run` return `system`'s answer.** Rewrite its comment to say what nil and false mean. Run the shell spec again; expected: 0 failures.

- [ ] **Step 3: Write the failing destroy specs** in `spec/container_image_destroy_spec.rb`.
  - **Lets and stubs:**
    - Drop the `version_command` let.
    - Add `let(:builds_command) { ["podman", "images", "--quiet", "--filter", "label=built-as=#{image_name}"] }`.
    - Add `let(:builds) { "img1\nimg2\n" }` and `let(:leftovers) { "" }`.
    - Add `let(:containers_command) { ["podman", "ps", "-aq", "--filter", "ancestor=img1", "--filter", "ancestor=img2"] }`.
    - Replace the `before` with:

      ```ruby
      allow(shell).to receive(:run).and_return(true)
      allow(shell).to receive(:capture).with(*builds_command).and_return(builds, leftovers)
      allow(shell).to receive(:capture).with(*containers_command).and_return(strays)
      ```

  - **Changed and new examples:**
    - "asks podman which containers came from the image" becomes "asks podman which containers came from any build". It expects `capture` with `*containers_command`.
    - Under context "when the image was never built", add context "with containers from an untagged build" (`strays` `"aaa\n"`) → "removes them" (expects `run` with `"podman", "rm", "-f", "aaa"`).
    - Under "when the image was never built", change "does not ask podman for containers" to sit in context "without a build left" (`builds` `""`). It asserts `capture` was never called with `*containers_command`.
    - New context "when podman leaves a build in place" (`leftovers` `"img2\n"`) → "raises", with the exact message `"podman left builds of gemvault-test:latest in place: img2"`.
    - Context "without podman": stub `run` with `*list_command, silent: true` to return `nil`. Its three examples become:
      - "raises nothing";
      - "says nothing";
      - "asks podman for no builds" (`capture` never called with `*builds_command`).
    - Context "when podman cannot reach its images" stays as it is; its stub answers `false`.
  - Run `bundle exec rspec spec/container_image_destroy_spec.rb spec/container_image_lifecycle_spec.rb`. Expected: the new and changed examples fail and the rest pass. If the lifecycle spec stubs `--version`, update it to the `image ls` call.

- [ ] **Step 4: Implement `destroy` in `spec/support/container_image.rb`** as described under Interfaces.
  - Rewrite the comment above `destroy` to match: quiet when podman is missing; a notice when podman is present but can't list images; a raise when a build survives.
  - In the `remove_untagged_builds` comment, add that a container still using a build stops prune from removing it, which is why containers of every build go first.
  - Keep the `label` comment.

- [ ] **Step 5: Run the specs.**
  - Run `bundle exec rspec spec/container_image_destroy_spec.rb spec/container_image_lifecycle_spec.rb spec/container_image_build_spec.rb spec/shell_spec.rb`. Expected: 0 failures.
  - Run `bundle exec rubocop spec/`. Expected: no offenses.

- [ ] **Step 6: Check against real podman.** Use `bundle exec ruby -Ispec -e` scripts that build a `ContainerImage` named `gv-teardown-probe:latest` with its default `Shell`. Use `/workspace/tmp` for any context dir, and remove the probe images afterwards.
  1. **Untagged build with a container still using it:**
     - build a probe image `FROM gemvault-test:latest` with `--label built-as=gv-teardown-probe:latest`;
     - `podman create` a container from it;
     - re-tag `gemvault-test:latest` as the probe name so the first build is untagged;
     - run `destroy`.
     - Expected: no error, and `podman images -q --filter label=built-as=gv-teardown-probe:latest` prints nothing.
     - Then `podman untag gemvault-test:latest gv-teardown-probe:latest`. Do not remove `gemvault-test:latest` itself.
  2. **Broken podman:** run `destroy` with `GEMVAULT_PODMAN_RUNTIME=/nonexistent/crun`. Expected: prints the "cannot reach its images" notice.
  3. **No podman:** run `destroy` with `PATH` lacking podman. Expected: returns nil and prints nothing.

- [ ] **Step 7: Qualify the teardown docs.** A build that failed part way has no final image to carry the label, so its layers stay cached.
  - `Dockerfile.test:28`: "(a rebuild reuses the cached layer; `rake spec:teardown spec:build` drops it unless a build that failed part way left it cached)".
  - CLAUDE.md fidelity item 4: "...`rake spec:teardown spec:build` drops the cached layer, unless a build that failed part way left it behind, and brings it level."
  - `spec/support/latest_toolchain.rb` header: the same qualifier after "brings it level".

- [ ] **Step 8: Commit** with the message "Remove containers of every build at teardown and fail while a build survives".

### Task 4: Name what the toolchain report actually knows

**Files:**
- Modify: `spec/integration/latest_toolchain_spec.rb:14,18`
- Modify: `spec/support/latest_toolchain.rb:11`
- Modify: `CLAUDE.md:170-172`

**Interfaces:**
- Produces: the report line `"$1 release unknown: no version in rubygems.org's reply"`. It replaces "rubygems.org could not be reached", which also fired when the reply couldn't be parsed.

- [ ] **Step 1: Change both expected strings** in `latest_toolchain_spec.rb` to `"RubyGems release unknown: no version in rubygems.org's reply"` and `"Bundler release unknown: no version in rubygems.org's reply"`. Run `bundle exec rspec spec/integration/latest_toolchain_spec.rb`; expected: those 2 examples fail.
- [ ] **Step 2: Change the echo** in `REPORT`. Run the spec again; expected: 5 examples, 0 failures.
- [ ] **Step 3: Edit the CLAUDE.md Testing sentence.** "offline it says the release is unknown." becomes "offline its examples fail, reporting the release as unknown rather than the image as behind."
- [ ] **Step 4: Commit** with the message "Say the toolchain report found no version instead of guessing why".

### Task 5: Hold the older-Bundler example to the Bundler it leaves

**Files:**
- Modify: `spec/integration/older_bundler_spec.rb:28-29`

- [ ] **Step 1: Chain `.without("now running bundler 4.0.23")`** onto the `fail_showing(...)` in "leaves the vault unredirected". `fail_showing` defines `without` (`spec/support/scenario_outcome.rb`).
- [ ] **Step 2: Run and sabotage.**
  - Run `bundle exec rspec spec/integration/older_bundler_spec.rb -e "leaves the vault unredirected"`. Expected: 1 example, 0 failures.
  - Temporarily change the `.without` text to `"now running bundler"`. Expected: it fails, which proves the chain is checked. Revert.
- [ ] **Step 3: Commit** with the message "Check the older-Bundler scenario leaves 4.0.23 behind".

### Task 6: Specify the fixture preamble without a container

**Files:**
- Delete: `spec/integration/fixture_preamble_spec.rb`
- Create: `spec/fixture_script_spec.rb`

**Interfaces:**
- Consumes:
  - `FixtureScript.preamble`, which ends with `gemvault new` and `gemvault add` and exports `WORKDIR` via `mktemp -d`;
  - `GemFixtures::TMP_ROOT`, the repo's `tmp/`.
- The spec:
  - runs host `bash -c` with env `{"PATH" => "<repo>/exe:#{ENV.fetch("PATH")}", "TMPDIR" => TMP_ROOT}`, so the tree's `gemvault` runs and nothing touches `/tmp`;
  - starts in a `Dir.mktmpdir` under TMP_ROOT;
  - runs the preamble, then `pwd`, then `rm -rf "$WORKDIR"`;
  - removes its start directory in an `after` hook.

- [ ] **Step 1: Write the spec.** Use `RSpec.describe FixtureScript`, then `describe ".preamble"`, then `it "leaves the shell where it started"`. It expects the last output line (Open3 `capture2e`) to equal the start directory, and the exit status to succeed. Give the run a helper named `preamble_run`. No comments.
- [ ] **Step 2: Prove it can fail.**
  - Temporarily remove the `(` and `)` lines from `FixtureScript.build_gem` and run `bundle exec rspec spec/fixture_script_spec.rb`. Expected: it fails, with the last line ending in `/gems/vault_test_gem`.
  - Restore the subshell, then run again. Expected: 1 example, 0 failures.
- [ ] **Step 3: Delete the integration spec.** Run `git rm spec/integration/fixture_preamble_spec.rb`, then `bundle exec rubocop spec/fixture_script_spec.rb`. Expected: no offenses.
- [ ] **Step 4: Commit** with the message "Specify the fixture preamble on the host".

### Task 7: Changelog history as each release told it

**Files:**
- Modify: `CHANGELOG.md`

- [ ] **Step 1: Restore 0.1.5's Added bullets** from `git show v0.1.5:CHANGELOG.md`, word for word:
  - "Tarball vault format" (`manifest.json` index, not "plain-text `manifest`");
  - `gemvault upgrade` ("preserving every gem and timestamp, writing a `.bak` backup by default, with `--dry-run` and `--no-backup` flags. It is a no-op on an already-current vault.").
- [ ] **Step 2: Restore 0.2.2's two json bullets** from `git show v0.2.2:CHANGELOG.md`, word for word. They are "`gemvault new` no longer raises `cannot load such file -- json`…It is now a declared runtime dependency." and "Reading a vault through the Bundler source no longer raises…which is what activation could not do."
- [ ] **Step 3: Add a Removed section under 0.2.7**, after its Changed section. The gemspec had `add_dependency "json"` at v0.2.2 and has none at v0.2.7.

```markdown
### Removed
- `json` is no longer a runtime dependency. The manifest is plain text and
  gemvault never loads json at runtime, so the `cannot load such file -- json`
  failures 0.2.2 fixed by declaring it are retired outright (issue #25).
```

- [ ] **Step 4: Fix the date and the link.**
  - Change the 0.1.3 heading date to `2026-07-04`, the date of the `v0.1.3` tag and of its rubygems.org release.
  - Add `[Unreleased]: https://github.com/gillisd/gemvault/compare/v0.3.1...HEAD` above `[0.3.1]:`.
- [ ] **Step 5: Verify.**
  - `grep -n "see Changed" CHANGELOG.md`: every hit sits in a release that has a Changed section saying what it refers to.
  - `git diff --stat CHANGELOG.md`: only CHANGELOG changes.
- [ ] **Step 6: Commit** with the message "Give older releases their own changelog wording back".

### Task 8: Whole-branch verification

- [ ] **Step 1: Run `bundle exec rake spec:teardown spec:build`.** This exercises the new teardown on the real image. Expected: exit 0 and no "left … in place" line.
- [ ] **Step 2: Run `bundle exec rake 2>&1 | tee /workspace/tmp/pr35-round2-rake.log`.** Expected: exit 0, minitest and RSpec with 0 failures, RuboCop with no offenses, and RubyCritic passing its threshold.
- [ ] **Step 3: Report** counts and the RubyCritic score to the user, then ask before pushing and before editing the PR description. In the description:
  - the checksum bullet goes;
  - the cooldown text changes;
  - the teardown text changes;
  - the `fixture_preamble_spec` mention moves to `spec/fixture_script_spec.rb`.
