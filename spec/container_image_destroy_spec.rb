RSpec.describe "ContainerImage#destroy" do
  include_context "with a stubbed container shell"

  let(:rmi_command) { ["podman", "rmi", image_name] }
  let(:prune_command) { ["podman", "image", "prune", "--force", "--filter", "label=built-as=#{image_name}"] }
  let(:exists_command) { ["podman", "image", "exists", image_name] }
  let(:version_command) { ["podman", "--version"] }
  let(:list_command) { ["podman", "image", "ls", "--quiet"] }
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

  it "says nothing" do
    image.destroy
    expect(log.string).to be_empty
  end

  context "when the image cannot be removed" do
    before { allow(shell).to receive(:run).with(*rmi_command).and_return(false) }

    it "raises" do
      expect { image.destroy }.to raise_error(ContainerImage::Error, "podman rmi of gemvault-test:latest failed")
    end
  end

  context "when the untagged builds cannot be removed" do
    before { allow(shell).to receive(:run).with(*prune_command).and_return(false) }

    it "raises" do
      expect { image.destroy }
        .to raise_error(ContainerImage::Error, "podman image prune of gemvault-test:latest builds failed")
    end
  end

  context "when the image was never built" do
    before { allow(shell).to receive(:run).with(*exists_command, silent: true).and_return(false) }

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

  context "without podman" do
    before { allow(shell).to receive(:run).with(*version_command, silent: true).and_return(false) }

    it "raises nothing" do
      expect { image.destroy }.not_to raise_error
    end

    it "says nothing" do
      image.destroy
      expect(log.string).to be_empty
    end

    it "asks podman for no images" do
      image.destroy
      expect(shell).not_to have_received(:run).with(*list_command, silent: true)
    end
  end

  context "when podman cannot reach its images" do
    before { allow(shell).to receive(:run).with(*list_command, silent: true).and_return(false) }

    it "leaves the image" do
      image.destroy
      expect(shell).not_to have_received(:run).with(*rmi_command)
    end

    it "leaves the builds a rebuild left untagged" do
      image.destroy
      expect(shell).not_to have_received(:run).with(*prune_command)
    end

    it "says it left them in place" do
      image.destroy
      expect(log.string)
        .to eq("podman cannot reach its images; left gemvault-test:latest and its earlier builds in place\n")
    end
  end
end
