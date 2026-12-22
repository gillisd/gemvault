require "open3"
require "tmpdir"

RSpec.describe FixtureScript do
  describe ".preamble" do
    let(:start) { Dir.mktmpdir("preamble", GemFixtures::TMP_ROOT.tap(&:mkpath).to_s) }

    after { FileUtils.rm_rf(start) }

    def preamble_run
      script = %(cd #{start}\n#{described_class.preamble}\npwd\nrm -rf "$WORKDIR"\n)
      env = { "PATH" => "#{GemFixtures::TMP_ROOT.parent.join("exe")}:#{ENV.fetch("PATH")}",
              "TMPDIR" => GemFixtures::TMP_ROOT.to_s }
      Open3.capture2e(env, "bash", "-c", script)
    end

    it "leaves the shell where it started", :aggregate_failures do
      output, status = preamble_run

      expect(status).to be_success
      expect(output.lines.last.chomp).to eq(start)
    end
  end
end
