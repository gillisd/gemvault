RSpec.describe "ContainerImage#destroy" do
  include_context "with a stubbed container shell"

  let(:rmi_command) { ["podman", "rmi", image_name] }
  let(:prune_command) { ["podman", "image", "prune", "--force", "--filter", "label=built-as=#{image_name}"] }
  let(:exists_command) { ["podman", "image", "exists", image_name] }
  let(:list_command) { ["podman", "image", "ls", "--quiet"] }
  let(:builds_command) do
    ["podman", "images", "--quiet", "--filter", "label=built-as=#{image_name}", "--filter", "dangling=true"]
  end
  let(:ancestors) { %W[#{image_name} img1 img2] }
  let(:containers_command) { ["podman", "ps", "-aq", *ancestors.flat_map { |id| ["--filter", "ancestor=#{id}"] }] }
  let(:builds) { "img1\nimg2\n" }
  let(:leftovers) { "" }
  let(:strays) { "" }

  before do
    allow(shell).to receive(:run).and_return(true)
    allow(shell).to receive(:capture).with(*builds_command).and_return(builds, leftovers)
    allow(shell).to receive(:capture).with(*containers_command).and_return(strays)
  end

  it "removes the image" do
    image.destroy
    expect(shell).to have_received(:run).with(*rmi_command)
  end

  it "removes the builds a rebuild left untagged" do
    image.destroy
    expect(shell).to have_received(:run).with(*prune_command)
  end

  it "asks podman which containers came from any build" do
    image.destroy
    expect(shell).to have_received(:capture).with(*containers_command)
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

    it "removes them before the untagged builds", :aggregate_failures do
      image.destroy
      expect(shell).to have_received(:run).with("podman", "rm", "-f", "aaa", "bbb").ordered
      expect(shell).to have_received(:run).with(*prune_command).ordered
    end
  end

  context "when the containers cannot be removed" do
    let(:strays) { "aaa\n" }

    before { allow(shell).to receive(:run).with("podman", "rm", "-f", "aaa").and_return(false) }

    it "raises" do
      expect { image.destroy }
        .to raise_error(ContainerImage::Error, "podman rm of gemvault-test:latest containers failed")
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

  context "when podman leaves a build in place" do
    let(:leftovers) { "img2\n" }

    it "raises" do
      expect { image.destroy }
        .to raise_error(ContainerImage::Error, "podman left builds of gemvault-test:latest in place: img2")
    end
  end

  context "when the image carries no build label" do
    let(:builds) { "" }
    let(:ancestors) { [image_name] }
    let(:strays) { "aaa\n" }

    it "removes the containers made from it" do
      image.destroy
      expect(shell).to have_received(:run).with("podman", "rm", "-f", "aaa")
    end
  end

  context "when the image was never built" do
    let(:ancestors) { %w[img1 img2] }

    before { allow(shell).to receive(:run).with(*exists_command, silent: true).and_return(false) }

    it "does not ask podman to remove the image" do
      image.destroy
      expect(shell).not_to have_received(:run).with(*rmi_command)
    end

    it "removes the builds a rebuild left untagged" do
      image.destroy
      expect(shell).to have_received(:run).with(*prune_command)
    end

    context "with containers from an untagged build" do
      let(:strays) { "aaa\n" }

      it "removes them" do
        image.destroy
        expect(shell).to have_received(:run).with("podman", "rm", "-f", "aaa")
      end
    end

    context "without a build left" do
      let(:builds) { "" }

      it "does not ask podman for containers" do
        image.destroy
        expect(shell).not_to have_received(:capture).with(*containers_command)
      end
    end
  end

  context "without podman" do
    before { allow(shell).to receive(:run).with(*list_command, silent: true).and_return(nil) }

    it "raises nothing" do
      expect { image.destroy }.not_to raise_error
    end

    it "says nothing" do
      image.destroy
      expect(log.string).to be_empty
    end

    it "asks podman for no builds" do
      image.destroy
      expect(shell).not_to have_received(:capture).with(*builds_command)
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
