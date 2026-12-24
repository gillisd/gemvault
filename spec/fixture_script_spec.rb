require "open3"
require "tmpdir"

RSpec.describe FixtureScript do
  describe ".preamble" do
    let(:start) { Dir.mktmpdir("preamble", GemFixtures::TMP_ROOT.tap(&:mkpath).to_s) }
    let(:bin) { GemFixtures::TMP_ROOT.parent.join("exe").to_s }

    after { FileUtils.rm_rf(start) }

    def preamble_run
      script = %(cd #{start}\n#{described_class.preamble}\npwd\nrm -rf "$WORKDIR"\n)
      env = { "PATH" => "#{bin}:#{ENV.fetch("PATH")}", "TMPDIR" => GemFixtures::TMP_ROOT.to_s }
      Open3.capture2e(env, "bash", "-c", script)
    end

    it "leaves the shell where it started", :aggregate_failures do
      output, status = preamble_run

      expect(status).to be_success
      expect(output.lines.last.chomp).to eq(start)
    end

    context "with a gemvault that fails" do
      let(:bin) do
        Pathname(start).join("bin").tap(&:mkpath).tap do |dir|
          dir.join("gemvault").tap { |stub| stub.write("#!/bin/sh\nexit 1\n") }.chmod(0o755)
        end.to_s
      end

      it "stops the preamble" do
        _output, status = preamble_run

        expect(status).not_to be_success
      end
    end
  end
end
