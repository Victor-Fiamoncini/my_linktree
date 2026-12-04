require "spec_helper"
require "open3"
require "tmpdir"
require "fileutils"

# Drives the real bin/check-generator-note, wired up as .githooks/commit-msg the way bin/setup
# installs it, inside a throwaway repository: the script's behavior is all git state.
RSpec.describe "bin/check-generator-note" do
  root = File.expand_path("../..", __dir__)

  around do |example|
    Dir.mktmpdir("generator-note") do |dir|
      @repo = dir
      example.run
    end
  end

  def run!(*command, chdir: @repo)
    output, status = Open3.capture2e(*command, chdir: chdir)
    raise "#{command.join(' ')} failed:\n#{output}" unless status.success?
    output
  end

  def run(*command, chdir: @repo)
    Open3.capture2e(*command, chdir: chdir)
  end

  def write(path, content = "# #{path}\n")
    FileUtils.mkdir_p(File.join(@repo, File.dirname(path)))
    File.write(File.join(@repo, path), content)
  end

  def commit!(message, *paths, hook: true)
    run!("git", "add", *paths)
    run!("git", "commit", "-q", *("--no-verify" unless hook), "-m", message)
  end

  # A repository on `master` whose first commit adds the script and hook, so it is the baseline.
  define_method(:init_repo) do |commit_script: true|
    run!("git", "init", "-q", "-b", "master")
    run!("git", "config", "user.name", "Spec")
    run!("git", "config", "user.email", "spec@example.com")
    run!("git", "config", "commit.gpgsign", "false")
    FileUtils.mkdir_p(File.join(@repo, "bin"))
    FileUtils.mkdir_p(File.join(@repo, ".githooks"))
    FileUtils.cp(File.join(root, "bin/check-generator-note"), File.join(@repo, "bin"))
    FileUtils.cp(File.join(root, ".githooks/commit-msg"), File.join(@repo, ".githooks"))
    run!("git", "config", "core.hooksPath", ".githooks")
    commit!("Add the generator-note check", "bin", ".githooks") if commit_script
  end

  describe "as the commit-msg hook" do
    before { init_repo }

    it "accepts a merge whose default message has no note, though master added generated files" do
      run!("git", "switch", "-q", "-c", "feature")
      write("README.md")
      commit!("Docs", "README.md")
      run!("git", "switch", "-q", "master")
      write("app/models/widget.rb")
      commit!("Add Widget\n\nGenerated with: bin/rails generate model Widget", "app")
      run!("git", "switch", "-q", "feature")

      output, status = run("git", "merge", "--no-ff", "--no-edit", "master")

      expect(status).to be_success, output
    end

    it "rejects amending away the note of a commit that added a generated file" do
      write("app/controllers/widgets_controller.rb")
      commit!("Add widgets\n\nGenerated with: bin/rails generate controller Widgets", "app")

      output, status = run("git", "commit", "--amend", "-m", "Add widgets")

      expect(status).not_to be_success
      expect(output).to include("app/controllers/widgets_controller.rb")
    end

    it "doesn't take a message that reads --amend for an amend" do
      write("app/controllers/widgets_controller.rb")
      commit!("Add widgets\n\nGenerated with: bin/rails generate controller Widgets", "app")
      write("README.md")
      run!("git", "add", "README.md")

      output, status = run("git", "commit", "-m", "--amend")

      expect(status).to be_success, output
    end

    it "accepts an amend that keeps the note" do
      write("app/controllers/widgets_controller.rb")
      commit!("Add widgets\n\nGenerated with: bin/rails generate controller Widgets", "app")

      output, status = run("git", "commit", "--amend", "-m", "Add widgets!\n\nGenerated with: bin/rails generate controller Widgets")

      expect(status).to be_success, output
    end
  end

  describe "--range" do
    it "fails, rather than checking nothing, when the commit that added it is out of reach" do
      init_repo
      write("README.md")
      commit!("Docs", "README.md")
      write("app/models/widget.rb")
      commit!("Add Widget, no note", "app", hook: false)
      clone = File.join(@repo, "shallow")
      run!("git", "clone", "-q", "--depth", "1", "file://#{@repo}", clone)

      output, status = run("bin/check-generator-note", "--range", "HEAD", chdir: clone)

      expect(status).not_to be_success
      expect(output).to match(/baseline|shallow/i)
    end

    it "passes while the script itself isn't committed yet" do
      init_repo(commit_script: false)
      write("README.md")
      commit!("Docs", "README.md")

      output, status = run("bin/check-generator-note", "--range", "HEAD")

      expect(status).to be_success, output
    end

    it "with no range, checks the branch from where it left origin/master, though master isn't local" do
      init_repo
      write("app/models/legacy.rb")
      commit!("Legacy model, no note", "app", hook: false)
      run!("git", "switch", "-q", "-c", "feature")
      write("app/jobs/sync_job.rb")
      commit!("Sync job, no note", "app", hook: false)
      clone = File.join(@repo, "clone")
      run!("git", "clone", "-q", "-b", "feature", "file://#{@repo}", clone)

      output, status = run("bin/check-generator-note", "--range", chdir: clone)

      expect(status).not_to be_success
      expect(output).to include("app/jobs/sync_job.rb")
      expect(output).not_to include("app/models/legacy.rb")
    end
  end
end
