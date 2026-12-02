require 'minitest/autorun'
require 'stringio'
require 'capistrano/all'
require 'capistrano/deploy'
require 'capistrano/opscomplete'
require_relative 'support/recording_backend'

# Like `capistrano/setup` (which would load stages from config/deploy/), so backends see the DSL (`release_path` etc.)
include Capistrano::DSL # rubocop:disable Style/MixinUsage

Rake.application.options.trace = false
# SSHKit re-raises errors from its host threads; don't also print them
Thread.report_on_exception = false

# Base class for tests of the Capistrano tasks. Tasks run against RecordingBackend.
class TaskTest < Minitest::Test
  DEPLOY_TO = '/var/www/app'.freeze

  def setup
    Capistrano::Configuration.reset!
    Rake::Task.tasks.each(&:reenable)
    RecordingBackend.reset!
    SSHKit.config.backend = RecordingBackend
    SSHKit.config.output = SSHKit::Formatter::BlackHole.new(StringIO.new)
    set :deploy_to, DEPLOY_TO
  end

  private

  def set(key, value)
    Capistrano::Configuration.env.set(key, value)
  end

  def server(name, properties)
    Capistrano::Configuration.env.server(name, properties)
  end

  def run_task(name, *args)
    Rake::Task[name].invoke(*args)
  end

  # Answers commands matching `pattern` (on `host`, or on all hosts) with `stdout` and `exit_status`.
  # Later stubs take precedence.
  def stub_command(pattern, stdout: '', exit_status: 0, host: nil)
    RecordingBackend.stubs << RecordingBackend::Stub.new(pattern: pattern, host: host, stdout: stdout, exit_status: exit_status)
  end

  def commands
    RecordingBackend.commands
  end

  def commands_on(host)
    commands.select { |command| command.host == host }.map(&:command)
  end

  def hosts_running(command)
    commands.select { |recorded| recorded.command == command }.map(&:host).sort
  end

  def release_path
    "#{DEPLOY_TO}/current"
  end
end
