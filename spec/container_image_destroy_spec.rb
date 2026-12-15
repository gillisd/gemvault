RSpec.describe "ContainerImage#destroy" do
  include_context "with a stubbed container shell"

  let(:rmi_command) { ["podman", "rmi", image_name] }
  let(:prune_command) { ["podman", "image", "prune", "--force", "--filter", "label=built-as=#{image_name}"] }
  let(:strays) { "" }

  before { allow(shell).to receive_messages(run: true, capture: strays) }

  it "removes the image" do
    image.destroy
    expect(shell).to have_received(:run).with(*rmi_command)
  end

  it "removes the builds a rebuild left untagged" do
    image.destroy
    expect(shell).to have_received(:run).with(*prune_command)
  end

  it "asks podman which containers came from the image" do
    image.destroy
    expect(shell).to have_received(:capture).with("podman", "ps", "-aq", "--filter", "ancestor=#{image_name}")
  end

  context "when containers from the image are still around" do
    let(:strays) { "aaa\nbbb\n" }

    it "removes them" do
      image.destroy
      expect(shell).to have_received(:run).with("podman", "rm", "-f", "aaa", "bbb")
    end

    it "removes them before the image", :aggregate_failures do
      image.destroy
      expect(shell).to have_received(:run).with("podman", "rm", "-f", "aaa", "bbb").ordered
      expect(shell).to have_received(:run).with(*rmi_command).ordered
    end
  end

  context "when no containers came from the image" do
    it "removes no containers" do
      image.destroy
      expect(shell).not_to have_received(:run).with("podman", "rm", "-f")
    end
  end

  it "raises when the image cannot be removed" do
    allow(shell).to receive(:run).with(*rmi_command).and_return(false)
    expect { image.destroy }.to raise_error(ContainerImage::Error, /gemvault-test:latest/)
  end

  context "when the untagged builds cannot be removed" do
    before { allow(shell).to receive(:run).with(*prune_command).and_return(false) }

    it "raises" do
      expect { image.destroy }
        .to raise_error(ContainerImage::Error, "podman image prune of gemvault-test:latest builds failed")
    end
  end

  context "when the image was never built" do
    before do
      allow(shell).to receive(:run).with("podman", "image", "exists", image_name, silent: true).and_return(false)
    end

    it "does not ask podman to remove the image" do
      image.destroy
      expect(shell).not_to have_received(:run).with(*rmi_command)
    end

    it "does not ask podman for containers" do
      image.destroy
      expect(shell).not_to have_received(:capture)
    end

    it "removes the builds a rebuild left untagged" do
      image.destroy
      expect(shell).to have_received(:run).with(*prune_command)
    end
  end

  context "without a working podman" do
    before { allow(shell).to receive(:run).and_return(false) }

    it "raises nothing" do
      expect { image.destroy }.not_to raise_error
    end
  end
end
