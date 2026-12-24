# PR #35 Third-Review Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve every issue and suggestion from the third review of PR #35 (branch `gem-install-cleared-sources`, tip `f7502fd`).

**Architecture:** First move the toolchain to the RubyGems and Bundler just released. Then make teardown count only the builds it made, so images built `FROM` the test image stay out of it. Make the fixture preamble stop when a vault command fails. Tighten the tests the review found loose. Correct the wording the review found wrong.

**Tech Stack:** Ruby 4.0 / 3.4, RubyGems 4.1.4, Bundler 4.1.4, minitest, RSpec 3, podman 6.2.1.

**Spec:** the third-review findings below. Each one names the task that resolves it.

| # | Finding | Task |
|---|---------|------|
| I1 | `builds` also matches images built `FROM` the test image, which inherit its label. Teardown then force-removes their containers and keeps raising "left builds" | 2 |
| I2 | The `remove_containers` comment says containers don't carry their image's label. They do | 2 |
| I3 | RubyGems and Bundler 4.1.4 are released; the host and the image run 4.1.3 | 1 |
| I4 | `gemvault new … && gemvault add …` hides a failing vault command from `set -e`. `fixture_script_spec` passes anyway | 3 |
| I5 | The cooldown warning is misdescribed (in `vault.rb`, the CHANGELOG and the PR body). RubyGems decides it one gem at a time, prints it once per process, and names the first source | 4 |
| S1 | No spec checks that containers go before prune | 2 |
| S2 | Nothing checks which bytes `download` writes | 4 |
| S3 | No spec covers the `podman rm` failure path | 2 |
| S4 | The cooldown warning examples aren't anchored to the vault's path | 4 |
| S5 | `older_bundler_spec` writes `4.0.23` as a literal | 5 |
| S6 | `test_created_at_for_tuple_is_unknown` has a code identifier in its name | 4 |
| S7 | The offline wording "no version in rubygems.org's reply" is wrong when nothing replied. CLAUDE.md says "its examples fail" when only two of them do | 5 |
| S8 | The teardown caveat leaves out untagged builds made before builds were labelled | 2 |
| S9 | The PR body says Unreleased has "three fixes" and that each tagged release has its own changelog section | 7 |
| S10 | The 0.2.3 section is missing PR #19 (`gemvault new` creates missing parent directories) | 6 |
| S11 | The 0.2.7 entry's issue #25 citation reads as if #25 were the missing-json error | 6 |

Out of scope, still deferred from round two: `builds` trusts `Shell#capture`, which drops the exit status; the unquoted `cd` in `fixture_script_spec`; a doubled id in `confirm_removed`'s message.

## Global Constraints

- Specs come first. Every behaviour change has a spec or test that you watched fail.
- Specs and tests carry no comments.
- `it` strings and minitest names carry no commas, conjunctions, conditionals or code. Contexts start with when/with/without. Helper method names carry no conjunction or preposition.
- Do not edit `.rubocop.yml` or `.rubycritic.yml`, and add no inline exemptions.
- Integration specs run only commands a user would type.
- Container fidelity: no `ENV` or `-e` for `GEM_HOME`, `GEM_PATH` or `BUNDLE_APP_CONFIG`.
- Never write to `/tmp`; use `/workspace/tmp` or the repo's `tmp/`. No Ruby `sleep`. No class names ending in -er or -or.
- No git command that rewrites history. Commit per task. Do not push or edit the PR without the user's OK.
- Run a minitest file alone with `bundle exec ruby -Ilib -Itest test/<file>`.
- Podman is shared: probe images and containers get a `gv-` prefix and are removed afterwards. Never remove `gemvault-test:latest` outside `rake spec:teardown`.

## Review Focus

1. **A developer with their own image built `FROM gemvault-test:latest` runs `rake spec:teardown`.** Their image and its running containers must survive, and the teardown must succeed. Pinned in Task 2 (dangling filter spec plus the Step 6 real-podman check).
2. **A preamble whose `gemvault add` fails** must stop the scenario, not carry on to a misleading later failure. Pinned in Task 3.
3. **A teardown where containers still use an untagged build** must remove those containers before the prune. Pinned in Task 2 (ordering spec).
4. **A `download` that writes the wrong gem** must fail on the host. Pinned in Task 4.
5. **A cooldown warning that names a source other than the vault** must not satisfy the cooldown spec. Pinned in Task 4.

---

### Task 1: Move to RubyGems and Bundler 4.1.4

**Files:**
- Modify: nothing tracked. The host toolchain and the gitignored `Gemfile.lock` change, and the image is rebuilt.

- [ ] **Step 1: See the guard fail.** Run `bundle exec rspec spec/integration/latest_toolchain_spec.rb`. Expected: 2 failures, reporting "RubyGems 4.1.3 installed and 4.1.4 released" and "Bundler 4.1.3 installed and 4.1.4 released".
- [ ] **Step 2: Update the host.** Run `gem update --system`, `gem install bundler` and `bundle update --bundler`. Then `gem -v; bundle -v` should print 4.1.4 twice.
- [ ] **Step 3: Rebuild the image.** Run `bundle exec rake spec:teardown spec:build`. Then `podman run --rm gemvault-test:latest sh -c 'gem -v; bundle -v'` should print 4.1.4 twice.
- [ ] **Step 4: Rerun the guard.** Run `bundle exec rspec spec/integration/latest_toolchain_spec.rb`. Expected: 5 examples, 0 failures.
- [ ] **Step 5: Record and continue.** There is nothing to commit. Write a ledger line with the versions.

### Task 2: Teardown counts only its own builds

**Files:**
- Modify: `spec/support/container_image.rb` (`builds`, `remove_containers`, `confirm_removed` and their comments)
- Modify: `spec/container_image_destroy_spec.rb`
- Modify: `Dockerfile.test:27-29`, `CLAUDE.md` fidelity item 4, `spec/support/latest_toolchain.rb:4-5`

**Interfaces:**
- Produces: private `untagged_builds -> Array<String>`, which replaces `builds`. It returns the ids from `capture(*Podman.command("images", "--quiet", "--filter", "label=built-as=<name>", "--filter", "dangling=true"))`. On podman 6.2.1 that is only the untagged builds a rebuild left. An image built `FROM` the test image inherits the label but carries its own tag, so it isn't dangling.
- `remove_containers`: ancestors are `(exists? ? [@name] : []) + untagged_builds`. The rest is unchanged.
- `confirm_removed`: raises `ContainerImage::Error, "podman left builds of #{@name} in place: #{ids.join(" ")}"` when `untagged_builds` is non-empty.
- The `remove_containers` comment is replaced with this text:

  ```ruby
  # A container carries its image's labels, but so does every image built FROM
  # this one, so containers are found by what they were made from: the tagged
  # image and each untagged build.
  ```

- The `untagged_builds` comment says that an image built FROM this one inherits the label but keeps its own tag, which is why only dangling images count.

- [ ] **Step 1: Write the failing specs** in `spec/container_image_destroy_spec.rb`:
  - Change `builds_command` to add `"--filter", "dangling=true"` after the label filter. Every stub and expectation that uses it now needs the narrower command.
  - In context "when containers from the image are still around", add:

    ```ruby
    it "removes them before the untagged builds", :aggregate_failures do
      image.destroy
      expect(shell).to have_received(:run).with("podman", "rm", "-f", "aaa", "bbb").ordered
      expect(shell).to have_received(:run).with(*prune_command).ordered
    end
    ```

  - Add context "when the containers cannot be removed" (strays `"aaa\n"`, `run` with `"podman", "rm", "-f", "aaa"` returning false). Its example is "raises", with the exact message `"podman rm of gemvault-test:latest containers failed"`.
- [ ] **Step 2: Run the specs.**
  - Run `bundle exec rspec spec/container_image_destroy_spec.rb`. Expected: the examples that capture `builds_command` fail, because the stubbed command no longer matches. The ordering and rm-failure examples pass against the current code.
  - To prove the ordering example can fail: move `remove_containers` after `remove_untagged_builds` in `remove_everything`, rerun, and expect "removes them before the untagged builds" to fail. Restore the order.
  - To prove the rm-failure example can fail: delete the `|| raise(...)` on `podman rm`, rerun, and expect "raises" to fail. Restore it.
- [ ] **Step 3: Implement** `untagged_builds`, `remove_containers` and `confirm_removed` as described under Interfaces, with the two comments.
- [ ] **Step 4: Run the specs and RuboCop.**
  - Run `bundle exec rspec spec/container_image_destroy_spec.rb spec/container_image_lifecycle_spec.rb spec/container_image_build_spec.rb spec/shell_spec.rb`. Expected: 0 failures.
  - Run `bundle exec rubocop spec/`. Expected: no offenses.
- [ ] **Step 5: Qualify the teardown caveat** in the three docs. Each now says the cached layer survives "unless a build that failed part way, or an untagged one made before builds were labelled, left it cached". Keep each file's sentence otherwise as it is.
- [ ] **Step 6: Check against real podman.** Use a `ContainerImage` named `gv-teardown-probe:latest`, built in `/workspace/tmp`:
  1. Build the probe `FROM gemvault-test:latest` with `--label built-as=gv-teardown-probe:latest`.
  2. Rebuild it with a different `RUN` line, so the first build is left dangling.
  3. Build `gv-teardown-child:latest` `FROM localhost/gv-teardown-probe:latest`, then `podman create` a container from the child and one from the dangling build.
  4. Run `destroy` through `bundle exec ruby -e`.

  Expected:
  - no error;
  - `podman images -q --filter label=built-as=gv-teardown-probe:latest --filter dangling=true` prints nothing;
  - `gv-teardown-child:latest` and its container still exist;
  - the container from the dangling build is gone.

  Afterwards, remove the child container, the child image and anything left with the probe label.
- [ ] **Step 7: Commit** with the message "Count only the image's own builds at teardown".

### Task 3: The fixture preamble stops at a failing vault command

**Files:**
- Modify: `spec/support/fixture_script.rb` (`preamble`, `additional_vault`, `vault_add_commands`)
- Modify: `spec/fixture_script_spec.rb`

**Interfaces:**
- `vault_add_commands(gems, vault = "test")` joins with `"\n"`, not `" && "`.
- `preamble` and `additional_vault` put `gemvault new $WORKDIR/<vault>` on its own line, ahead of the add commands.
- `preamble` assigns `WORKDIR=$(mktemp -d)` and then runs `export WORKDIR` on a separate line, so `set -e` also catches a failing `mktemp`.
- The spec helper becomes `preamble_run(bin)`. It puts `bin` first on `PATH`. The existing example passes the tree's `exe` directory.

- [ ] **Step 1: Write the failing spec.**
  - Add context "with a gemvault that fails". Its `let(:bin)` is a directory under the example's start dir, holding an executable `gemvault` that runs `#!/bin/sh` then `exit 1`.
  - Its example is "stops the preamble", expecting `status` not to be success.
  - Move the existing example's bin into a `let(:bin)` set to the tree's `exe` directory.
- [ ] **Step 2: Run it.** Run `bundle exec rspec spec/fixture_script_spec.rb`. Expected: "stops the preamble" fails, because the `&&` chain lets the script reach `pwd` and exit 0.
- [ ] **Step 3: Implement** the line-per-command preamble as described under Interfaces.
- [ ] **Step 4: Run it again, plus scenarios that use `additional_vault`.**
  - Run `bundle exec rspec spec/fixture_script_spec.rb`. Expected: 2 examples, 0 failures.
  - Run `grep -rln "additional_vault\|FixtureScript.preamble" spec/integration | head -3 | xargs bundle exec rspec`. Expected: 0 failures.
- [ ] **Step 5: Commit** with the message "Stop the fixture preamble at a failing vault command".

### Task 4: Pin the vault source's download and cooldown behaviour

**Files:**
- Modify: `test/rubygems_vault_through_rubygems_test.rb`
- Modify: `spec/integration/gem_cooldown_spec.rb`
- Modify: `lib/rubygems/source/vault.rb` (the comment above `created_at`)
- Modify: `CHANGELOG.md` (the Unreleased cooldown bullet)

- [ ] **Step 1: Tighten the tests.**
  - Rename `test_created_at_for_tuple_is_unknown` to `test_publish_time_is_unknown`.
  - In `test_resolver_spec_downloads_from_vault`, keep the path assertion and add `assert_equal "alpha-2.0.0", Gem::Package.new(path).spec.full_name`. Bind `path` to the `download` result.
  - In both cooldown warning examples, anchor the expectation on the vault: `succeed_showing("#{LoneVault::PATH} does not provide gem publish times")`.
- [ ] **Step 2: Prove they can fail.**
  - In `vault.rb#download`, temporarily write `bytes[0, 10]`. Run `bundle exec ruby -Ilib -Itest test/rubygems_vault_through_rubygems_test.rb`; expected: `test_resolver_spec_downloads_from_vault` fails. Revert.
  - Temporarily anchor the cooldown examples on `"/elsewhere.gemv does not provide gem publish times"`. Run `bundle exec rspec spec/integration/gem_cooldown_spec.rb`; expected: 2 failures. Restore the `LoneVault::PATH` anchor.
- [ ] **Step 3: Correct the cooldown wording.**
  - Replace the last two sentences of the `created_at` comment with: "RubyGems warns of that once, naming the first source of a gem none of whose candidate versions has a publish time, and otherwise lets the vault's versions past a cooldown silently."
  - In the CHANGELOG cooldown bullet, replace "RubyGems warns of that when no source in the command publishes times." with "RubyGems warns of that once, for the first gem none of whose candidates has a publish time."
- [ ] **Step 4: Run everything touched.**
  - The test file should give 4 tests, 0 failures.
  - `bundle exec rspec spec/integration/gem_cooldown_spec.rb` should give 4 examples, 0 failures.
  - `bundle exec rubocop lib test spec/integration/gem_cooldown_spec.rb` should report no offenses.
- [ ] **Step 5: Commit** with the message "Pin what the vault source downloads and whose cooldown warning shows".

### Task 5: Wording the specs and docs got wrong

**Files:**
- Modify: `spec/integration/older_bundler_spec.rb:30`
- Modify: `spec/integration/latest_toolchain_spec.rb:14,18`, `spec/support/latest_toolchain.rb:11`
- Modify: `CLAUDE.md` (the Testing-section offline sentence)

- [ ] **Step 1: Use the constant.** Change the `.without` to `.without("now running bundler #{OlderBundlerScenarios::BUNDLER}")`.
- [ ] **Step 2: Change the expected offline wording.** In both `latest_toolchain_spec` strings, use `"<Tool> release unknown: the gem source gave no version"`. Run the spec; expected: those 2 examples fail.
- [ ] **Step 3: Change the REPORT echo** to `"$1 release unknown: the gem source gave no version"`. Run the spec; expected: 5 examples, 0 failures.
- [ ] **Step 4: Edit the CLAUDE.md sentence.** "offline its examples fail, reporting the release as unknown rather than the image as behind." becomes "offline its two version checks fail, and it reports the release as unknown rather than the image as behind."
- [ ] **Step 5: Run the older-Bundler spec.** Run `bundle exec rspec spec/integration/older_bundler_spec.rb`. Expected: 7 examples, 0 failures.
- [ ] **Step 6: Commit** with the message "Word the toolchain report and older-Bundler check from what they know".

### Task 6: Changelog entries the review found missing

**Files:**
- Modify: `CHANGELOG.md`

- [ ] **Step 1: Add PR #19 to 0.2.3.** Add a `### Fixed` section above `### Removed` (merge 06604f6, "create missing parent directories for gemvault new"):

```markdown
### Fixed
- `gemvault new` creates missing parent directories of the vault path instead
  of failing.
```

- [ ] **Step 2: Reword 0.2.7's citation.** In the Fixed bullet, "(issue #25)" becomes "(retired with the move off json, issue #25)".
- [ ] **Step 3: Verify.**
  - `git show 380d745 --stat` confirms the fix touched `gemvault new`.
  - `grep -n "## \[0.2.3\]" -A12 CHANGELOG.md` shows Fixed above Removed.
- [ ] **Step 4: Commit** with the message "Log the 0.2.3 parent-directory fix".

### Task 7: Whole-branch verification

- [ ] **Step 1: Run the full suite.** Run `bundle exec rake > <workspace>/final-rake.log 2>&1`. Expected: exit 0, 0 failures, RuboCop clean, and RubyCritic passing.
- [ ] **Step 2: Report to the user, then ask before pushing.** Once they approve, update the PR body:
  - "three fixes" → "two fixes";
  - "gives each tagged release its own section" → "files each entry under the release that first carried it";
  - align the Cooldown bullet with Task 4's wording;
  - mention 4.1.4 and the third review;
  - refresh the test-plan numbers.
