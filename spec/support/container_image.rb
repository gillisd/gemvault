require_relative "shell"
require_relative "podman"

# The cached podman image the integration specs run inside: building it,
# checking for it, and tearing it down. ContainerHelper owns running containers
# from it; this owns the image itself.
class ContainerImage
  # Building this image pulls a base image over the network and starts a
  # container to run the Dockerfile's layers, so it fails for reasons that have
  # nothing to do with gemvault. On 2026-07-29 a runner's crun refused to create
  # the container for the `dnf install` layer ("unknown version specified"),
  # reddening both integration jobs on two consecutive runs; the identical
  # commit then built cleanly on rerun with the same runner image, the same
  # podman and the same base-image digest.
  #
  # Nothing in the exit status distinguishes that from a real Dockerfile error,
  # so every failure is retried and every retry is announced. A genuinely broken
  # Dockerfile still fails the build -- it just takes ATTEMPTS tries to say so,
  # and such a failure is fast because it never reaches the network.
  ATTEMPTS = 3

  class Error < StandardError; end

  def initialize(name:, root:, digest:, shell: Shell.new, log: $stdout)
    @name = name
    @root = root
    @digest = digest
    @shell = shell
    @log = log
  end

  def exists?
    @shell.run(*Podman.command("image", "exists", @name), silent: true)
  end

  def build
    1.upto(ATTEMPTS) { |attempt| return true if built_on_attempt?(attempt) }

    raise Error, "podman build of #{@name} failed after #{ATTEMPTS} attempts"
  end

  # What `rake spec:setup` wants: the image present, without paying to rebuild
  # one that already is.
  def ensure_built
    build unless exists?
  end

  # Idempotent so that `rake clobber` and a teardown of a tree that never built
  # the image both stay quiet, as does one on a machine without podman. A
  # podman that cannot reach its storage (a stopped podman machine) still holds
  # the images, so the teardown says it left them rather than pass for done.
  def destroy
    return unless podman_installed?
    return @log.puts(unreachable_notice) unless podman_ready?

    remove_tagged_build if exists?
    remove_untagged_builds
  end

  private

  def podman_installed?
    @shell.run(*Podman.command("--version"), silent: true)
  end

  # A podman that cannot reach its storage fails every command that touches
  # images, so listing them tells it apart from one that can remove them.
  def podman_ready?
    @shell.run(*Podman.command("image", "ls", "--quiet"), silent: true)
  end

  def unreachable_notice
    "podman cannot reach its images; left #{@name} and its earlier builds in place"
  end

  def remove_tagged_build
    remove_containers
    @shell.run(*Podman.command("rmi", @name)) || raise(Error, "podman rmi of #{@name} failed")
  end

  # A rebuild moves the tag to the new image and leaves the one it replaced
  # untagged, and podman keeps every layer an untagged image stands on. One
  # such build left behind keeps the `gem update --system` layer in the cache,
  # so the build after a teardown reuses a RubyGems and Bundler of whatever age
  # that layer is instead of fetching the newest -- and fetching the newest is
  # why the image is torn down when latest_toolchain_spec.rb says it is behind.
  def remove_untagged_builds
    @shell.run(*Podman.command("image", "prune", "--force", "--filter", "label=#{label}")) ||
      raise(Error, "podman image prune of #{@name} builds failed")
  end

  # What every finished build of this image carries, so that one which has
  # lost the tag to a later build can still be found. A build that failed part
  # way has no final image to carry it, and its cached layers stay behind.
  def label
    "built-as=#{@name}"
  end

  def built_on_attempt?(attempt)
    command = build_command
    @log.puts command.join(" ")
    return true if @shell.run(*command)

    @log.puts "#{@name} build attempt #{attempt} of #{ATTEMPTS} failed; retrying" unless attempt == ATTEMPTS
    false
  end

  # The digest goes in as a build arg because Dockerfile.test reads the tree
  # through a bind mount, whose contents podman does not fold into its layer
  # cache key. It is what makes a build notice that the source changed.
  def build_command
    Podman.command("build", "--network=host", "-v", "#{@root}:/src:ro,z",
                   "--build-arg", "SOURCE_DIGEST=#{@digest}", "--label", label,
                   "-t", @name, "-f", "Dockerfile.test", ".")
  end

  def remove_containers
    strays = @shell.capture(*Podman.command("ps", "-aq", "--filter", "ancestor=#{@name}")).split
    return if strays.empty?

    @shell.run(*Podman.command("rm", "-f", *strays)) ||
      raise(Error, "podman rm of #{@name} containers failed")
  end
end
