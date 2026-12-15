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
