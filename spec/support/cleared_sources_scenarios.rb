require_relative "lone_vault"

# A machine whose configured gem source offers mygem and mydep at 2.0.0,
# installing mygem with every source but the vault cleared. The offers are
# newer than anything a vault here holds, so an install that draws on the
# configured source shows in the scenario's output as a 2.0.0.
module ClearedSourcesScenarios
  INSTALL = "gem install --clear-sources --source #{LoneVault::PATH} mygem".freeze
  RELATIVE_INSTALL = <<~SH.freeze
    cd #{File.dirname(LoneVault::PATH)}
    gem install --clear-sources --source #{File.basename(LoneVault::PATH)} mygem
  SH
  FILE_URI_INSTALL = "gem install --clear-sources --source file://#{LoneVault::PATH} mygem".freeze
  LOAD = %(ruby -e "require 'mygem'; puts 'loaded mygem ' + Mygem::VERSION").freeze
  ON_OFFER = [["mygem", "2.0.0"], ["mydep", "2.0.0"]].freeze
  MYDEP_DEPENDENCY = { "mygem" => [["mydep", ">= 0"]] }.freeze
  MYDEP_REQUIRE = {
    "mygem" => { "lib/mygem.rb" => %(require "mydep"\nmodule Mygem; VERSION = "1.0.0"; end) },
  }.freeze

  def self.plain_vault
    LoneVault.holding([["mygem", "1.0.0"]])
  end

  def self.versioned_vault
    LoneVault.holding([["mygem", "1.0.0"], ["mygem", "1.5.0"]])
  end

  def self.complete_vault
    LoneVault.holding([["mydep", "1.0.0"], ["mygem", "1.0.0"]], dependencies: MYDEP_DEPENDENCY, files: MYDEP_REQUIRE)
  end

  def self.incomplete_vault
    LoneVault.holding([["mygem", "1.0.0"]], dependencies: MYDEP_DEPENDENCY)
  end

  def self.unrelated_vault
    LoneVault.holding([["othergem", "1.0.0"]])
  end

  def self.absent_vault
    LoneVault.absent
  end

  def cleared_install(vault, install = INSTALL)
    podman_run(<<~SH)
      #{ConfiguredSource.offering(ON_OFFER)}
      #{DistroRuby.current_tree_as_system_gems}
      #{vault}
      #{ConfiguredSource.listing("mygem")}
      #{ConfiguredSource.listing("mydep")}
      #{install}
      #{LOAD}
    SH
  end
end

RSpec.configure do |config|
  config.include ClearedSourcesScenarios, :integration
end
