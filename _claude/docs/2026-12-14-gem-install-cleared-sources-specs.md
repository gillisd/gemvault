# Cleared-Sources Gem Install Specs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

## Spec skeleton

The examples this plan adds or changes, as empty RSpec. The first group is the request; the other three are what it takes to run it on the latest RubyGems and to keep the neighbouring examples honest.

New, `spec/integration/gem_install_cleared_sources_spec.rb`:

```ruby
RSpec.describe "gem install --clear-sources --source /path/to/vault.gemv mygem", :integration do
  it "installs the gem"
  it "makes the gem loadable"

  context "when the configured source offers a newer version of the gem" do
    it "installs the version the vault holds"
  end

  context "when the gem depends on another gem the vault holds" do
    it "installs the dependency"
    it "makes the gem loadable"

    context "when the configured source offers a newer version of the dependency" do
      it "installs the version the vault holds"
    end
  end

  context "when the gem depends on a gem only the configured source offers" do
    it "names the dependency it could not find"
    it "installs nothing"
  end

  context "when only the configured source offers the gem" do
    it "names the gem it could not find"
    it "installs nothing"
  end

  context "without a vault at the path" do
    it "names the vault it could not find"
  end
end
```

New, `spec/integration/latest_toolchain_spec.rb`:

```ruby
RSpec.describe "the integration image", :integration do
  it "runs the latest released RubyGems"
  it "runs the latest released Bundler"
end
```

One example added to `spec/integration/gem_install_spec.rb`:

```ruby
RSpec.describe "gem install with vault source", :integration do
  it "extracts the gem out of the vault"
end
```

One example changed in `spec/integration/older_bundler_spec.rb`, which stops naming the newest Bundler's version:

```ruby
RSpec.describe "bundle install from a plugin source on a Bundler without the after-eval hook", :integration do
  context "when the project then moves to a newer Bundler and addresses its vault" do
    it "leaves the vault unredirected"
  end
end
```

Added while the plan was carried out (Amendments, item 1), in `spec/container_image_destroy_spec.rb`; "does not ask podman to remove the image" replaces "removes nothing":

```ruby
RSpec.describe "ContainerImage#destroy" do
  it "removes the builds a rebuild left untagged"

  context "when the untagged builds cannot be removed" do
    it "raises"
  end

  context "when the image was never built" do
    it "does not ask podman to remove the image"
    it "removes the builds a rebuild left untagged"
  end
end
```

**Goal:** Pin `gem install --clear-sources --source /path/to/vault.gemv mygem` end to end on the latest RubyGems and Bundler, and leave it passing there.

**Architecture:** One integration spec runs the invocation verbatim inside the test container, on a machine whose configured gem source offers newer copies of the same gems, so an install that draws on anything but the vault shows up as a `2.0.0`. The image moves to the newest RubyGems and Bundler first, because that is where the invocation is broken today; the spec is written red against that image and a one-line change to the vault source turns it green.

**Tech Stack:** Ruby 4.0, RubyGems 4.1.2, Bundler 4.1.2, RSpec 3 (integration specs in podman containers), Minitest, RuboCop, RubyCritic.

**Spec:** The request, verbatim: "write /rspec3 specs to replicate a near identical usage pattern to the one i gave you, end to end, and validating that that pattern works in full", the pattern being `gem install --clear-sources --source /path/to/vault.gemv mygem`; and the project rule added the same day, `CLAUDE.md` § "Latest RubyGems and Bundler". There is no separate design doc: the skeleton above is the contract.

## What planning found

Each of these was reproduced in a scratch copy of the tree against prototype images. None of it is in the working tree yet.

1. **The invocation is broken on the latest RubyGems.** RubyGems 4.1.2 calls `source.dependency_resolver_set(@prerelease, compact_indexes: @compact_indexes)` (`rubygems/resolver/best_set.rb`). `Gem::Source::Vault#dependency_resolver_set(prerelease = nil)` takes no keyword, so every `gem install --source <vault>` dies with `wrong number of arguments (ArgumentError)`, with or without `--clear-sources`. 4.1.1 and older do not pass the keyword.
2. **Nothing in the suite can see it.** The image runs Fedora's packaged RubyGems 4.0.22 and pins Bundler 4.1.0, CI pins Bundler 4.1.0 and never updates RubyGems, and the unit suites never drive the resolver (115 tests and 447 core examples pass on 4.1.2).
3. **The five existing gem-install examples never install out of the vault.** `FixtureScript.preamble` leaves the shell in the gem's build directory, and RubyGems takes a matching `.gem` file from the working directory ahead of any source. A marked copy confirmed it: the installed gem came from the file, and `--verbose` printed no `Extracting ... from vault` line.

With every change below applied, the integration suite ran 209 examples with 0 failures on an image built from the changed `Dockerfile.test`, carrying RubyGems 4.1.2 and Bundler 4.1.2. The code blocks in the tasks are the files that run used, verbatim.

## Decisions to confirm

1. **The image floats.** `gem update --system` and an unpinned `gem install bundler` on Fedora's Ruby: a Fedora machine whose user keeps RubyGems current. The alternative is pinning exact versions and bumping them by hand, which is the staleness that hid finding 1.
2. **A guard that needs rubygems.org.** `latest_toolchain_spec.rb` compares the image with the newest releases. CI rebuilds the image every run, so it passes there; locally it goes red after an upstream release until `rake spec:teardown spec:build`. Dropping Task 1's two examples opts out.
3. **The CI change cannot be checked locally.** `rubygems: latest` and `bundler: latest` on `ruby/setup-ruby`, JRuby job included; the first CI run on the branch is the check.
4. **Tasks 3 and 4 go past "write specs".** Task 3 is the fix that turns the new spec green; Task 4 makes the older examples install from the vault. Strike Task 4 and nothing else changes. Strike Task 3 and the branch ends red by design.

## Global Constraints

- Latest RubyGems and Bundler, per `CLAUDE.md`. Both were 4.1.2 on 2026-12-14; run the checks in that section first, and if either has moved on, the version numbers in the Expected lines below move with it.
- Work on a new branch, `gem-install-cleared-sources`, cut from `master`. New commits only: no amend, rebase, reset or force-push. Do not push, open a PR, release or change the version.
- No comments in spec example files. `it` and `context` strings are prose: no commas, no `and`/`or`/`so`, no code or literals; conditions live in `context` strings, which start with `when`, `with` or `without`.
- New helper method names under `spec/` hold no conjunction and no preposition. No class or module name ends in "er" or "or". No Ruby `sleep`.
- Never write to `/tmp` on the host: prefix commands that make temp files with `TMPDIR=/workspace/tmp`.
- No edits to `.rubocop.yml` or `.rubycritic.yml`, no inline disables.
- Container fidelity (`CLAUDE.md`): no `ENV`/`-e` for `GEM_HOME`, `GEM_PATH` or `BUNDLE_APP_CONFIG`, and `bundler-source-vault` stays out of `Dockerfile.test`.
- Containers share the host network and the gem index binds `127.0.0.1:8808`: never run two integration `rspec` processes at once.
- The older gem-install examples run the gemvault baked into the image, so `bundle exec rake spec:build` after any change under `lib/`. The new scenarios install the tree's gem themselves.
- Commands: `bundle exec rspec <paths>`, `bundle exec rubocop <paths>`, and for everything `bundle exec rake spec:build` then `TMPDIR=/workspace/tmp bundle exec rake` (about ten minutes).

## Review Focus

All five are exercised by Task 2, which owns the scenarios.

1. The machine's configured source offers a newer `mygem`: the vault's 1.0.0 is installed, not the 2.0.0.
2. `mygem` depends on a gem the vault also holds, and the configured source offers that dependency newer: both come from the vault.
3. `mygem` depends on a gem only the configured source offers: the install fails naming the dependency and installs nothing.
4. The vault does not hold `mygem` and the configured source does: the install fails and installs nothing.
5. No file at the vault path: the install fails naming the path.

Not pinned, and RubyGems' own behaviour: a `.gem` file in the working directory beats every source (the scenarios remove the build directory instead), and `--source` given before `--clear-sources` is discarded.

## Amendments

What carrying the plan out changed. The tasks below are left as they were written.

1. **Task 1: tearing the image down did not refresh RubyGems and Bundler.** A rebuild moves the tag to the new image and leaves the one it replaced untagged, and podman keeps the layers under an untagged image cached. `rake spec:teardown spec:build` therefore reused the cached `gem update --system` layer whenever an earlier build was still around, which is the usual state after any change under `lib/`. Each build now carries the label `built-as=<image name>`, and `ContainerImage#destroy` also prunes the untagged builds that carry it. Checked against podman itself: with an untagged build standing on the same layers, the teardown removed it and the next build ran the toolchain step. It is its own commit, ahead of Task 1's. The build command the build and lifecycle examples expect gains `--label built-as=gemvault-test:latest`.

---

### Task 1: The suite runs the latest RubyGems and Bundler

**Files:**
- Create: `spec/integration/latest_toolchain_spec.rb`, `spec/support/latest_toolchain.rb`
- Modify: `Dockerfile.test` (the Bundler pin block), `.github/workflows/ci.yml` (three `ruby/setup-ruby` steps), `spec/integration/older_bundler_spec.rb` (one expectation), `CLAUDE.md` (Container fidelity item 4)

**Interfaces:**
- Produces: `LatestToolchain#toolchain_report -> [output, status]`, mixed into `:integration` groups. The output holds `RubyGems <installed> installed and <released> released`, then `RubyGems is the latest release` only when the two match, and the same pair for Bundler.

- [ ] **Step 1: Branch.** `git switch -c gem-install-cleared-sources`. The uncommitted `CLAUDE.md` rule and this plan come along and are committed in Step 9.

- [ ] **Step 2: Write the spec and its report.** `spec/integration/latest_toolchain_spec.rb`, then `spec/support/latest_toolchain.rb`:

```ruby
RSpec.describe "the integration image", :integration do
  it "runs the latest released RubyGems" do
    expect(toolchain_report).to succeed_showing("RubyGems is the latest release")
  end

  it "runs the latest released Bundler" do
    expect(toolchain_report).to succeed_showing("Bundler is the latest release")
  end
end
```

```ruby
# What the integration image runs, set against what rubygems.org has released.
# The project assumes the latest RubyGems and Bundler, and a cached image goes
# on running whatever was newest the day it was built, so the suite says when
# it has fallen behind. `rake spec:teardown spec:build` brings it level.
module LatestToolchain
  REPORT = <<~'SH'.freeze
    released() { gem search --remote --exact "$1" | sed -n "s/^$1 (\(.*\))$/\1/p"; }
    echo "RubyGems $(gem -v) installed and $(released rubygems-update) released"
    [ "$(gem -v)" = "$(released rubygems-update)" ] && echo "RubyGems is the latest release"
    echo "Bundler $(bundle -v) installed and $(released bundler) released"
    [ "$(bundle -v)" = "$(released bundler)" ] && echo "Bundler is the latest release"
    true
  SH

  def toolchain_report
    podman_run(REPORT)
  end
end

RSpec.configure do |config|
  config.include LatestToolchain, :integration
end
```

- [ ] **Step 3: Run** `bundle exec rspec spec/integration/latest_toolchain_spec.rb` (run `bundle exec rake spec:setup` first if the image is missing) — Expected: `2 examples, 2 failures`, the output showing `RubyGems 4.0.22 installed and 4.1.2 released` and `Bundler 4.1.0 installed and 4.1.2 released`.

- [ ] **Step 4: Replace the Bundler pin in `Dockerfile.test`** (the three comment lines and `RUN gem install --no-document bundler -v 4.1.0`) with:

```dockerfile
# The newest RubyGems and Bundler, whatever they are when the image is built:
# the project assumes its users run both, and the machinery these specs
# exercise is theirs, so a stale copy silently tests different code. Fedora's
# packaged RubyGems trails upstream -- 4.0.22 while 4.1.2 was current -- and
# 4.1.2 changed what it passes to every gem source, which broke `gem install
# --source` from a vault outright while this image stayed green. Bundler is
# installed in its own right because the update leaves the image's newest
# Bundler where it was, and it stays a regular gem rather than a default one.
RUN gem update --system --no-document \
	&& gem install --no-document bundler
```

- [ ] **Step 5: Rebuild and rerun.** `bundle exec rake spec:build`, then the command from Step 3 — Expected: `2 examples, 0 failures`.

- [ ] **Step 6: Stop naming the newest Bundler in `spec/integration/older_bundler_spec.rb`.** Run `bundle exec rspec spec/integration/older_bundler_spec.rb` — Expected: 1 failure, `missing: "now running bundler 4.1.0"`. In "leaves the vault unredirected", replace the `.to fail_showing(...)` line with:

```ruby
        .to fail_showing("Could not reach host gemvault.invalid")
        .without("now running bundler #{OlderBundlerScenarios::BUNDLER}")
```

Rerun — Expected: `7 examples, 0 failures`.

- [ ] **Step 7: CI.** In `.github/workflows/ci.yml`, in each of the three `ruby/setup-ruby@v1` steps, replace `bundler: '4.1.0'` with the two lines `rubygems: latest` and `bundler: latest`.

- [ ] **Step 8: `CLAUDE.md`, Container fidelity item 4.** Replace the item with:

```markdown
4. **RubyGems and Bundler are the newest released when the image is built, not
   Fedora's packages.** `Dockerfile.test` runs `gem update --system` and
   installs Bundler unpinned: the machinery under test is theirs, and every
   spec passed on Fedora's RubyGems 4.0.22 while `gem install --source` from a
   vault was broken on 4.1.2. `spec/integration/latest_toolchain_spec.rb` fails
   when a cached image falls behind; `rake spec:teardown spec:build` brings it
   level.
```

- [ ] **Step 9: Run the integration suite, then commit.** `bundle exec rake spec:integration` — Expected: `197 examples, 5 failures`, all five in `spec/integration/gem_install_spec.rb` with `wrong number of arguments (ArgumentError)`. That is finding 1 surfacing; leave it red. `bundle exec rubocop spec/integration/latest_toolchain_spec.rb spec/support/latest_toolchain.rb spec/integration/older_bundler_spec.rb` — Expected: no offenses.

```bash
git add Dockerfile.test .github/workflows/ci.yml CLAUDE.md spec/integration/latest_toolchain_spec.rb \
  spec/support/latest_toolchain.rb spec/integration/older_bundler_spec.rb \
  _claude/docs/2026-12-14-gem-install-cleared-sources-specs.md
git commit -m "Run the suite on the latest RubyGems and Bundler"
```

### Task 2: The cleared-sources spec

**Files:**
- Create: `spec/integration/gem_install_cleared_sources_spec.rb`, `spec/support/configured_source.rb`, `spec/support/lone_vault.rb`, `spec/support/cleared_sources_scenarios.rb`

**Interfaces:**
- Consumes: `FixtureScript.gem_builds(gems:, files:, dependencies:)`, `FixtureScript.preamble(gems:, files:, dependencies:)`, `GemIndex.serve_preamble`, `GemIndex.gemrc_pointing_at_index`, `DistroRuby.current_tree_as_system_gems`, `ContainerHelper#podman_run(script)`, and the `succeed_showing` / `fail_showing` / `.without` matchers.
- Produces (each fragment is a `String` of shell):
  - `ConfiguredSource.offering(gems)`: opens a script; builds `gems` (`[[name, version], ...]`), serves them from the local index and names that index in the gemrc.
  - `ConfiguredSource.listing(name)`: prints `configured source offers <name> (<version>)`.
  - `LoneVault::PATH = "/path/to/vault.gemv"`, `LoneVault.holding(gems, dependencies: {}, files: {})`, `LoneVault.absent`.
  - `ClearedSourcesScenarios#cleared_install(vault) -> [output, status]` and the vault fragments `#plain_vault`, `#complete_vault`, `#incomplete_vault`, `#unrelated_vault`, `#absent_vault`.

- [ ] **Step 1: Create the spec as the skeleton** at the top of this plan (the first group, bodiless). Run `bundle exec rspec spec/integration/gem_install_cleared_sources_spec.rb` — Expected: `11 examples, 0 failures, 11 pending`.

- [ ] **Step 2: Write the three support files**, in this order: `spec/support/configured_source.rb`, `spec/support/lone_vault.rb`, `spec/support/cleared_sources_scenarios.rb`.

```ruby
# The gem source a machine consults before any flag on the command line has a
# say: the local index standing in for rubygems.org, named in the gemrc and
# offering fixture gems of its own. A scenario that turns on which source an
# install drew from puts the same gems on offer here at another version.
module ConfiguredSource
  # Opens a script. The gems are built in a subshell with a work directory of
  # their own, so neither that directory nor the shell's position leaks into
  # the fixture vault's preamble, and they land beside the tree's gems before
  # the index is generated from them.
  def self.offering(gems)
    <<~SH
      set -e
      (
      export WORKDIR=$(mktemp -d)
      #{FixtureScript.gem_builds(gems: gems, files: {}, dependencies: {})}
      mkdir -p /work/src
      cp $WORKDIR/gems/*/*.gem /work/src/
      )
      #{GemIndex.serve_preamble}
      #{GemIndex.gemrc_pointing_at_index}
    SH
  end

  # What the source lists for a gem, labelled in the scenario's output so an
  # example can show the offer an install passed over.
  def self.listing(name)
    %(echo "configured source offers $(gem search --remote --exact #{name})"\n)
  end
end
```

```ruby
# A vault at the path the scenario's command names, holding the only copies
# of its gems on the machine. The fixture's build directory goes once the
# vault is made: `gem install` takes a matching .gem file from the working
# directory ahead of any source, so a scenario run from that directory
# installs the file beside it and proves nothing about the vault.
module LoneVault
  PATH = "/path/to/vault.gemv".freeze

  def self.holding(gems, dependencies: {}, files: {})
    <<~SH
      #{FixtureScript.preamble(gems: gems, files: files, dependencies: dependencies)}
      mkdir -p #{File.dirname(PATH)}
      mv $WORKDIR/test.gemv #{PATH}
      cd /
      rm -rf $WORKDIR
    SH
  end

  def self.absent
    "rm -f #{PATH}\n"
  end
end
```

```ruby
# A machine whose configured gem source offers mygem and mydep at 2.0.0,
# installing mygem with every source but the vault cleared. The offers are
# newer than anything a vault here holds, so an install that draws on the
# configured source shows in the scenario's output as a 2.0.0.
module ClearedSourcesScenarios
  INSTALL = "gem install --clear-sources --source /path/to/vault.gemv mygem".freeze
  LOAD = %(ruby -e "require 'mygem'; puts 'loaded mygem ' + Mygem::VERSION").freeze
  ON_OFFER = [["mygem", "2.0.0"], ["mydep", "2.0.0"]].freeze
  NEEDING_MYDEP = { "mygem" => [["mydep", ">= 0"]] }.freeze
  REQUIRING_MYDEP = {
    "mygem" => { "lib/mygem.rb" => %(require "mydep"\nmodule Mygem; VERSION = "1.0.0"; end) },
  }.freeze

  def cleared_install(vault)
    podman_run(<<~SH)
      #{ConfiguredSource.offering(ON_OFFER)}
      #{DistroRuby.current_tree_as_system_gems}
      #{vault}
      #{ConfiguredSource.listing("mygem")}
      #{ConfiguredSource.listing("mydep")}
      #{INSTALL}
      #{LOAD}
    SH
  end

  def plain_vault
    LoneVault.holding([["mygem", "1.0.0"]])
  end

  def complete_vault
    LoneVault.holding([["mydep", "1.0.0"], ["mygem", "1.0.0"]], dependencies: NEEDING_MYDEP, files: REQUIRING_MYDEP)
  end

  def incomplete_vault
    LoneVault.holding([["mygem", "1.0.0"]], dependencies: NEEDING_MYDEP)
  end

  def unrelated_vault
    LoneVault.holding([["othergem", "1.0.0"]])
  end

  def absent_vault
    LoneVault.absent
  end
end

RSpec.configure do |config|
  config.include ClearedSourcesScenarios, :integration
end
```

- [ ] **Step 3: Give the examples their bodies.** The file in full:

```ruby
RSpec.describe "gem install --clear-sources --source /path/to/vault.gemv mygem", :integration do
  subject(:install) { cleared_install(vault) }

  let(:vault) { plain_vault }

  it "installs the gem" do
    expect(install).to succeed_showing("Successfully installed mygem-1.0.0", "1 gem installed")
  end

  it "makes the gem loadable" do
    expect(install).to succeed_showing("loaded mygem 1.0.0")
  end

  context "when the configured source offers a newer version of the gem" do
    it "installs the version the vault holds" do
      expect(install)
        .to succeed_showing("configured source offers mygem (2.0.0)", "Successfully installed mygem-1.0.0")
        .without("Successfully installed mygem-2.0.0")
    end
  end

  context "when the gem depends on another gem the vault holds" do
    let(:vault) { complete_vault }

    it "installs the dependency" do
      expect(install).to succeed_showing("Successfully installed mydep-1.0.0", "2 gems installed")
    end

    it "makes the gem loadable" do
      expect(install).to succeed_showing("loaded mygem 1.0.0")
    end

    context "when the configured source offers a newer version of the dependency" do
      it "installs the version the vault holds" do
        expect(install)
          .to succeed_showing("configured source offers mydep (2.0.0)", "Successfully installed mydep-1.0.0")
          .without("Successfully installed mydep-2.0.0")
      end
    end
  end

  context "when the gem depends on a gem only the configured source offers" do
    let(:vault) { incomplete_vault }

    it "names the dependency it could not find" do
      expect(install).to fail_showing("depends on mydep >= 0 which could not be found in any repository")
    end

    it "installs nothing" do
      expect(install).to fail_showing("configured source offers mydep (2.0.0)").without("Successfully installed")
    end
  end

  context "when only the configured source offers the gem" do
    let(:vault) { unrelated_vault }

    it "names the gem it could not find" do
      expect(install).to fail_showing("Could not find a valid gem 'mygem'")
    end

    it "installs nothing" do
      expect(install).to fail_showing("configured source offers mygem (2.0.0)").without("Successfully installed")
    end
  end

  context "without a vault at the path" do
    let(:vault) { absent_vault }

    it "names the vault it could not find" do
      expect(install).to fail_showing("Vault not found: /path/to/vault.gemv")
    end
  end
end
```

- [ ] **Step 4: Run** `bundle exec rspec spec/integration/gem_install_cleared_sources_spec.rb` — Expected: `11 examples, 9 failures`, each failure showing `wrong number of arguments (ArgumentError)` under the two `configured source offers` lines. The two "installs nothing" examples pass: nothing is installed when the install crashes either. Task 3 Step 6 shows them failing.

- [ ] **Step 5: Lint and commit.** `bundle exec rubocop spec/integration/gem_install_cleared_sources_spec.rb spec/support/configured_source.rb spec/support/lone_vault.rb spec/support/cleared_sources_scenarios.rb` — Expected: no offenses.

```bash
git add spec/integration/gem_install_cleared_sources_spec.rb spec/support/configured_source.rb \
  spec/support/lone_vault.rb spec/support/cleared_sources_scenarios.rb
git commit -m "Specify gem install from a vault with every other source cleared"
```

### Task 3: The vault source takes what RubyGems passes it

**Files:**
- Modify: `lib/rubygems/source/vault.rb` (`dependency_resolver_set`), `test/rubygems_source_vault_test.rb`, `CHANGELOG.md`

**Interfaces:**
- Produces: `Gem::Source::Vault#dependency_resolver_set(prerelease = nil, **_index_options) -> Gem::Resolver::VaultSet`. The keywords are swallowed: a vault consults no index. They are named because RuboCop rejects an unused keyword argument and the house style avoids an anonymous `**`.

- [ ] **Step 1: Add the unit test** to `test/rubygems_source_vault_test.rb`, after `test_dependency_resolver_set_with_prerelease`:

```ruby
  def test_dependency_resolver_set_with_compact_index_cache
    set = vault_source.dependency_resolver_set(false, compact_indexes: {})

    assert_instance_of Gem::Resolver::VaultSet, set
  end
```

- [ ] **Step 2: Run** `TMPDIR=/workspace/tmp bundle exec ruby -Ilib -Itest test/rubygems_source_vault_test.rb -n test_dependency_resolver_set_with_compact_index_cache` — Expected: 1 error, `ArgumentError: wrong number of arguments (given 2, expected 0..1)`.

- [ ] **Step 3: Change the signature** in `lib/rubygems/source/vault.rb` to the one in Interfaces. The body stays as it is.

- [ ] **Step 4: Run** `TMPDIR=/workspace/tmp bundle exec ruby -Ilib -Itest test/rubygems_source_vault_test.rb` — Expected: `11 tests, 17 assertions, 0 failures, 0 errors`.

- [ ] **Step 5: Rebuild and run both gem-install specs.** `bundle exec rake spec:build`, then `bundle exec rspec spec/integration/gem_install_cleared_sources_spec.rb spec/integration/gem_install_spec.rb` — Expected: `16 examples, 0 failures`.

- [ ] **Step 6: Show that the examples pin `--clear-sources`.** In `lib/rubygems_plugin.rb`, inside `add_source_option`, change `Gem.sources = [source]` to `Gem.sources << source`. Run `bundle exec rspec spec/integration/gem_install_cleared_sources_spec.rb` — Expected: `11 examples, 10 failures`, the output showing `Successfully installed mygem-2.0.0`; only "names the vault it could not find" passes, as it does not turn on the flag. Then `git restore lib/rubygems_plugin.rb`, confirm `git diff --quiet lib/rubygems_plugin.rb` exits 0, and rerun — Expected: `11 examples, 0 failures`.

- [ ] **Step 7: `CHANGELOG.md`.** Under `## [Unreleased]`, at the top of `### Fixed`:

```markdown
- `gem install --source <vault>` works on RubyGems 4.1.2. That release passes
  a compact-index cache to every gem source, and the vault source refused the
  new argument, so every install from a vault failed with `wrong number of
  arguments`.
```

- [ ] **Step 8: Lint and commit.** `bundle exec rubocop lib/rubygems/source/vault.rb test/rubygems_source_vault_test.rb` — Expected: no offenses.

```bash
git add lib/rubygems/source/vault.rb test/rubygems_source_vault_test.rb CHANGELOG.md
git commit -m "Accept the compact index cache RubyGems passes to every source"
```

### Task 4: The older gem-install examples install out of the vault

**Files:**
- Modify: `spec/integration/gem_install_spec.rb`, `spec/support/gem_install.rb` (`gem_install_script`)

**Interfaces:**
- Consumes: `GemInstall#run_gem_install(gem_name:, vault_flags:, assertions:)`. No signature changes.

- [ ] **Step 1: Add the example** to `spec/integration/gem_install_spec.rb`, after "shows vault messages with --verbose". It reuses that example's script, so it costs no extra container:

```ruby
  it "extracts the gem out of the vault" do
    expect(run_gem_install(gem_name: "vault_verbose", vault_flags: "--verbose --source $WORKDIR/test.gemv",
                           assertions: "true"))
      .to succeed_showing("Extracting vault_verbose-1.0.0.gem from vault at")
  end
```

- [ ] **Step 2: Run** `bundle exec rspec spec/integration/gem_install_spec.rb` — Expected: `6 examples, 1 failure`, `missing: "Extracting vault_verbose-1.0.0.gem from vault at"`. RubyGems installed the `.gem` file in the working directory.

- [ ] **Step 3: Leave the build directory before installing.** In `gem_install_script`, directly after the `#{preamble}` line of the heredoc, add the two lines `cd /` and `rm -rf $WORKDIR/gems`.

- [ ] **Step 4: Run** the command from Step 2 — Expected: `6 examples, 0 failures`.

- [ ] **Step 5: Everything.** `bundle exec rake spec:build`, then `TMPDIR=/workspace/tmp bundle exec rake` — Expected: minitest `116 tests, 0 failures, 0 errors`; rspec `656 examples, 0 failures` (447 core, 209 integration); RuboCop no offenses; RubyCritic at or above 90 (92.85 in the prototype, 92.66 before).

- [ ] **Step 6: Commit, then stop and report.** Nothing is pushed.

```bash
git add spec/integration/gem_install_spec.rb spec/support/gem_install.rb
git commit -m "Install from the vault in the gem install examples"
```
