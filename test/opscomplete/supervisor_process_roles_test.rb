require_relative '../test_helper'

class SupervisorProcessRolesTest < TaskTest
  PROCFILE = <<~PROCFILE.freeze
    # Comments and blank lines are not processes

    sidekiq: bundle exec sidekiq
    ssr: bundle exec vite ssr
  PROCFILE

  def setup
    super
    server 'web1', roles: %w[app web]
    server 'worker1', roles: %w[app web sidekiq]
    server 'db1', roles: %w[db]
    set :procfile_process_roles, { sidekiq: :sidekiq, ssr: :web }
    stub_command(/\Acat Procfile\z/, stdout: PROCFILE)
  end

  def test_gen_config_passes_each_server_its_formation
    run_task('opscomplete:supervisor:gen_config')

    assert_equal ['cat Procfile', 'supervisor_gen_config Procfile sidekiq=0,ssr=1'], commands_on('web1')
    assert_equal ['cat Procfile', 'supervisor_gen_config Procfile sidekiq=1,ssr=1'], commands_on('worker1')
    assert_empty commands_on('db1')
    assert_equal [release_path], commands.map(&:directory).uniq
  end

  def test_gen_config_with_a_process_on_several_roles
    set :procfile_process_roles, { sidekiq: :sidekiq, ssr: %i[db web] }

    run_task('opscomplete:supervisor:gen_config')

    assert_includes commands_on('db1'), 'supervisor_gen_config Procfile sidekiq=0,ssr=1'
  end

  def test_gen_config_uses_the_procfile_property
    server 'web1', roles: %w[app web], procfile: 'Procfile.production'
    stub_command(/\Acat Procfile.production\z/, stdout: PROCFILE)

    run_task('opscomplete:supervisor:gen_config')

    assert_includes commands_on('web1'), 'supervisor_gen_config Procfile.production sidekiq=0,ssr=1'
  end

  def test_gen_config_fails_for_a_process_without_roles
    stub_command(/\Acat Procfile\z/, stdout: "#{PROCFILE}mailer: bin/mailer\n")

    error = assert_raises(SSHKit::Runner::ExecuteError) { run_task('opscomplete:supervisor:gen_config') }

    assert_match(/Procfile has processes without roles in :procfile_process_roles: mailer/, error.message)
    refute(commands.any? { |command| command.command.start_with?('supervisor_gen_config') })
  end

  def test_gen_config_fails_for_roles_of_a_process_the_procfile_lacks
    stub_command(/\Acat Procfile\z/, stdout: "sidekiq: bundle exec sidekiq\n")

    error = assert_raises(SSHKit::Runner::ExecuteError) { run_task('opscomplete:supervisor:gen_config') }

    assert_match(/:procfile_process_roles has processes that Procfile lacks: ssr/, error.message)
  end

  def test_procfile_role_and_process_roles_exclude_each_other
    set :procfile_role, :web

    error = assert_raises(Capistrano::ValidationError) { run_task('opscomplete:supervisor:restart_procs') }

    assert_match(/either :procfile_process_roles or :procfile_role/, error.message)
  end

  def test_process_names_must_be_valid
    set :procfile_process_roles, { 'side kiq' => :sidekiq }

    error = assert_raises(Capistrano::ValidationError) { run_task('opscomplete:supervisor:restart_procs') }

    assert_match(/Invalid process name in :procfile_process_roles: "side kiq"/, error.message)
  end

  def test_process_roles_must_not_be_empty
    set :procfile_process_roles, {}

    assert_raises(Capistrano::ValidationError) { run_task('opscomplete:supervisor:restart_procs') }
  end

  def test_disable_runs_on_servers_without_processes
    run_task('opscomplete:supervisor:disable')

    assert_equal ['db1'], hosts_running('supervisor_disable')
  end

  def test_restart_procs_runs_on_servers_with_processes
    run_task('opscomplete:supervisor:restart_procs')

    assert_equal %w[web1 worker1], hosts_running('supervisor_restart_procs')
  end

  def test_stop_procs_runs_on_servers_with_processes
    run_task('opscomplete:supervisor:stop_procs')

    assert_equal %w[web1 worker1], hosts_running('supervisor_stop_procs')
  end

  def test_signal_procs_sends_the_signal_to_all_programs
    run_task('opscomplete:supervisor:signal_procs', 'USR1')

    assert_equal %w[web1 worker1], hosts_running('supervisor_signal_procs USR1')
  end

  def test_signal_procs_sends_the_signal_only_to_servers_running_the_program
    run_task('opscomplete:supervisor:signal_procs', 'TSTP', 'sidekiq')

    assert_equal ['worker1'], hosts_running('supervisor_signal_procs TSTP sidekiq')
  end

  def test_signal_procs_fails_for_an_unknown_program
    error = assert_raises(Capistrano::ValidationError) { run_task('opscomplete:supervisor:signal_procs', 'TSTP', 'mailer') }

    assert_match(/mailer is not in :procfile_process_roles/, error.message)
  end
end
