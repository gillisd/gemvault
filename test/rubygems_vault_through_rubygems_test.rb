require "test_helper"
require "rubygems/commands/install_command"
require_relative "support/rubygems_source_vault_case"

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
    found = Gem::Resolver::BestSet.new(Gem::SourceList.from([vault_source])).find_all(alpha_request)

    assert_equal %w[1.0.0 2.0.0], found.map { |spec| spec.version.to_s }.sort
  end

  def test_install_options_clear_every_source_but_vault
    Gem::Commands::InstallCommand.new.handle_options(["--clear-sources", "--source", @vault_path.to_s, "alpha"])

    assert_equal [Gem::Source::Vault], Gem.sources.sources.map(&:class)
  end

  def test_resolver_spec_downloads_from_vault
    found = vault_source.dependency_resolver_set.find_all(alpha_request).max_by(&:version)
    home = @tmpdir / "home"

    path = found.download(install_dir: home.to_s)

    assert_equal (home / "cache" / "alpha-2.0.0.gem").to_s, path
    assert_equal "alpha-2.0.0", Gem::Package.new(path).spec.full_name
  end

  def test_publish_time_is_unknown
    assert_nil vault_source.created_at_for_tuple(name_tuple("alpha", "2.0.0"))
  end

  private

  def alpha_request
    Gem::Resolver::DependencyRequest.new(Gem::Dependency.new("alpha"), nil)
  end
end
