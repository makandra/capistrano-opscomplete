require 'sshkit'

# An SSHKit backend that runs nothing. It records every command with its host and
# directory, and answers with the stubbed output and exit status (default: '' and 0).
class RecordingBackend < SSHKit::Backend::Abstract
  Command = Struct.new(:host, :command, :directory, keyword_init: true)
  Stub = Struct.new(:pattern, :host, :stdout, :exit_status, keyword_init: true)

  class << self
    attr_reader :commands, :stubs

    def reset!
      @mutex = Mutex.new
      @commands = []
      @stubs = []
    end

    def record(command)
      @mutex.synchronize { @commands << command }
    end
  end

  reset!

  private

  def execute_command(cmd)
    # The existence check that `within` runs before its block
    return cmd.exit_status = 0 if cmd.command.to_s.lstrip.start_with?('if test ! -d')

    line = [cmd.command, *cmd.args].join(' ')
    self.class.record(Command.new(host: host.hostname, command: line, directory: cmd.options[:in]))

    stub = self.class.stubs.reverse.find { |s| s.pattern.match?(line) && (s.host.nil? || s.host == host.hostname) }
    cmd.on_stdout(nil, stub.stdout) if stub
    cmd.exit_status = stub ? stub.exit_status : 0
  end
end
