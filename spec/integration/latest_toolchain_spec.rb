RSpec.describe "the integration image", :integration do
  it "runs the latest released RubyGems" do
    expect(toolchain_report).to succeed_showing("RubyGems is the latest release")
  end

  it "runs the latest released Bundler" do
    expect(toolchain_report).to succeed_showing("Bundler is the latest release")
  end
end
