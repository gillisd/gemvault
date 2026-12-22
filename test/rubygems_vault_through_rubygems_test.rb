require "test_helper"
require "rubygems/commands/install_command"
require_relative "support/rubygems_source_vault_case"

# Calls into the vault the way the running RubyGems does, rather than the way
# the vault expects to be called, so a RubyGems that changes what it passes
# to its sources fails here without a container.
class RubygemsVaultThroughRubygemsTest < RubygemsSourceVaultCase
  def setup
    super
    @sources = Gem.sources
  end

  def teardown
    Gem.sources = @sources
    super
  end

  def test_best_set_finds_gem_in_vault
    request = Gem::Resolver::DependencyRequest.new(Gem::Dependency.new("alpha"), nil)
    found = Gem::Resolver::BestSet.new(Gem::SourceList.from([vault_source])).find_all(request)

    assert_equal %w[1.0.0 2.0.0], found.map { |spec| spec.version.to_s }.sort
  end

  def test_install_options_clear_every_source_but_vault
    Gem::Commands::InstallCommand.new.handle_options(["--clear-sources", "--source", @vault_path.to_s, "alpha"])

    assert_equal [Gem::Source::Vault], Gem.sources.sources.map(&:class)
  end
end
