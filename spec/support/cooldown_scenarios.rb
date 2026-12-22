require_relative "lone_vault"

# A machine with mygem 1.0.0 installed out of a vault that has since been
# given mygem 2.0.0, asked what is outdated or to update while a cooldown
# holds back anything published too recently. A vault records no publish
# times, so RubyGems has nothing to hold back.
module CooldownScenarios
  OUTDATED = "gem outdated --cooldown 1 --clear-sources --source #{LoneVault::PATH}".freeze
  UPDATE = "gem update --cooldown 1 --clear-sources --source #{LoneVault::PATH} mygem".freeze

  def cooldown_run(command)
    podman_run(<<~SH)
      #{TreeGems.build_preamble}
      #{DistroRuby.current_tree_as_system_gems}
      #{LoneVault.holding([["mygem", "1.0.0"]])}
      gem install --clear-sources --source #{LoneVault::PATH} mygem
      #{LoneVault.holding([["mygem", "2.0.0"]])}
      #{command}
    SH
  end
end

RSpec.configure do |config|
  config.include CooldownScenarios, :integration
end
