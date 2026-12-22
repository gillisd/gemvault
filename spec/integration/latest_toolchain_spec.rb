RSpec.describe "the integration image", :integration do
  it "runs the latest released RubyGems" do
    expect(toolchain_report).to succeed_showing("RubyGems is the latest release")
  end

  it "runs the latest released Bundler" do
    expect(toolchain_report).to succeed_showing("Bundler is the latest release")
  end

  context "when rubygems.org cannot be reached" do
    subject(:report) { toolchain_report(LatestToolchain::UNREACHABLE) }

    it "says the latest RubyGems is unknown" do
      expect(report).to succeed_showing("RubyGems release unknown: no version in rubygems.org's reply")
    end

    it "says the latest Bundler is unknown" do
      expect(report).to succeed_showing("Bundler release unknown: no version in rubygems.org's reply")
    end

    it "does not call the image behind" do
      expect(report).to succeed.without("released")
    end
  end
end
