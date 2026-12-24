RSpec.describe "a cooldown with a vault as the only source", :integration do
  describe "gem outdated --cooldown 1 --clear-sources --source /path/to/vault.gemv" do
    it "lists the newer version the vault holds" do
      expect(cooldown_run(CooldownScenarios::OUTDATED)).to succeed_showing("mygem (1.0.0 < 2.0.0)")
    end

    it "warns that the vault publishes no times" do
      expect(cooldown_run(CooldownScenarios::OUTDATED))
        .to succeed_showing("#{LoneVault::PATH} does not provide gem publish times")
    end
  end

  describe "gem update --cooldown 1 --clear-sources --source /path/to/vault.gemv mygem" do
    it "installs the newer version the vault holds" do
      expect(cooldown_run(CooldownScenarios::UPDATE)).to succeed_showing("Successfully installed mygem-2.0.0")
    end

    it "warns that the vault publishes no times" do
      expect(cooldown_run(CooldownScenarios::UPDATE))
        .to succeed_showing("#{LoneVault::PATH} does not provide gem publish times")
    end
  end
end
