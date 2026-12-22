RSpec.describe "the fixture preamble", :integration do
  it "leaves the shell where it started" do
    expect(podman_run(%(cd /root\n#{FixtureScript.preamble}\necho "still in $(pwd)"\n)))
      .to succeed_showing("still in /root")
  end
end
