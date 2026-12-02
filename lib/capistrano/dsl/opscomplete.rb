module Capistrano
  module DSL
    # A whole capistrano/rake namespace, for grouping our helpers and tasks
    module Opscomplete
      # foreman's format for process names in a Procfile
      PROCFILE_PROCESS_NAME = /[A-Za-z0-9_-]+/.freeze

      def managed_ruby?
        test(:ruby_update_management_tool, 'managed')
      end

      def app_ruby_version
        release_ruby_version_file_path = release_path.join('.ruby-version').to_s

        # 1) Get version from capistrano configuration (highest precedence, 'override')
        if fetch(:opscomplete_ruby_version)
          debug("Using version from :opscomplete_ruby_version setting: #{fetch(:opscomplete_ruby_version)}.")
          fetch(:opscomplete_ruby_version)

        # 2) Get version from .ruby-version in release dir (after deploy:updating, before deploy:updated)
        elsif test("[ -f #{release_ruby_version_file_path} ]")
          debug("Using version from server's release_dir/.ruby-version file: #{capture(:cat, release_ruby_version_file_path)}")
          capture(:cat, release_ruby_version_file_path)

        # 3) Get version from local checkout/cwd
        elsif File.readable?('.ruby-version')
          debug("Using version from local (cwd) .ruby-version file: #{File.read('.ruby-version').strip}")
          File.read('.ruby-version').strip

        # FAIL: We have no idea which version to use
        else
          raise Capistrano::ValidationError, 'Could not find application\'s .ruby-version. Consider setting opscomplete_ruby_version.'
        end
      end

      def app_gemfile_bundled_with_version
        release_gemfile_lock_file_path = release_path.join('Gemfile.lock').to_s

        if test("[ -f #{release_gemfile_lock_file_path} ]")
          debug('found release_dir/Gemfile.lock')

          grep_command = [:grep, '-A', '1', '"BUNDLED WITH"', release_gemfile_lock_file_path]

          if test(*grep_command)
            bundled_with_lines = capture(*grep_command)
            version = bundled_with_lines.split.last
            debug("Using version #{version.inspect} from server's release_dir/Gemfile.lock file.")
            version
          else
            # old bundler versions did not write "BUNDLED WITH"
            debug('Gemfile.lock was found but did not contain "BUNDLED WITH"-section')
          end
        else
          debug('There was no Gemfile.lock to parse the bundler version')
        end
      end

      def ruby_installable_versions
        ruby_installable_versions = capture(:ruby_installable_versions).split("\n")
        ruby_installable_versions.map!(&:strip)
        ruby_installable_versions
      end

      def ruby_installed_versions
        ruby_installed_versions = capture(:ruby_installed_versions).split("\n")
        ruby_installed_versions.map!(&:strip)
        warn('Could not look up installed versions. This is probably the first ruby install.') if ruby_installed_versions.empty?
        ruby_installed_versions
      end

      def gem_installed?(name, version = nil)
        if version
          test(:ruby_installed_gem, name, '--version', "'#{version}'")
        else
          test(:ruby_installed_gem, name)
        end
      end

      def gem_install(name, version = nil, force = false) # rubocop:disable Style/OptionalBooleanParameter (public DSL)
        if version
          execute(:ruby_install_gem, name, '--version', "'#{version}'", force ? '--force' : '')
        else
          execute(:ruby_install_gem, name)
        end
      end

      def managed_nodejs?
        test('[ -f ${HOME}/.nodejs_managed_by_makandra ]')
      end

      def app_nodejs_version
        # 1) Get version from capistrano configuration (highest precedence, 'override')
        if fetch(:opscomplete_nodejs_version)
          debug("Using version from :opscomplete_nodejs_version setting: #{fetch(:opscomplete_nodejs_version)}.")
          app_version = fetch(:opscomplete_nodejs_version)

        # 2) Get version from version file in release dir (after deploy:updating, before deploy:updated)
        elsif capture(:nodejs_get_version, release_path)
          debug("Using version from server's release_dir/.nvmrc, .node-version or .tool-versions file: #{capture(:nodejs_get_version, release_path)}")
          app_version = capture(:nodejs_get_version, release_path)

        else
          raise Capistrano::ValidationError, 'Could not find application\'s Node.js version. Consider setting opscomplete_nodejs_version.'
        end

        normalize_nodejs_version(app_version)
      end

      def nodejs_installable_versions
        nodejs_installable_versions = capture(:nodejs_installable_versions).split("\n")
        nodejs_installable_versions.map { |version| normalize_nodejs_version(version) }
      end

      def nodejs_installed_versions
        nodejs_installed_versions = capture(:nodejs_installed_versions).split("\n")
        nodejs_installed_versions.map { |version| normalize_nodejs_version(version) }
      end

      def validation_error!(message)
        raise Capistrano::ValidationError, message unless dry_run?
      end

      def app_corepack_version
        if fetch(:opscomplete_corepack_version)
          debug("Using version from :opscomplete_corepack_version setting: #{fetch(:opscomplete_corepack_version)}.")
          corepack_version = fetch(:opscomplete_corepack_version)

        else
          corepack_version = nil
        end

        corepack_version
      end

      # The :procfile_process_roles setting with process names as strings and roles as arrays of symbols,
      # or nil when it is not set.
      def procfile_process_roles
        process_roles = fetch(:procfile_process_roles)
        return unless process_roles

        raise Capistrano::ValidationError, 'Set either :procfile_process_roles or :procfile_role, not both.' if fetch(:procfile_role)
        raise Capistrano::ValidationError, ':procfile_process_roles must name at least one process.' if process_roles.empty?

        process_roles.each_with_object({}) do |(process, roles), normalized|
          unless process.to_s.match?(/\A#{PROCFILE_PROCESS_NAME}\z/)
            raise Capistrano::ValidationError, "Invalid process name in :procfile_process_roles: #{process.to_s.inspect}"
          end

          normalized[process.to_s] = Array(roles).map(&:to_sym)
        end
      end

      # The servers that run Procfile processes
      def procfile_servers
        if procfile_process_roles
          roles(*procfile_process_roles.values.flatten.uniq)
        else
          roles(fetch(:procfile_role, :app))
        end
      end

      # The foreman formation for `host`, e.g. "sidekiq=0,web=1"
      def procfile_formation(host)
        procfile_process_roles.map do |process, roles|
          count = (roles.any? { |role| host.has_role?(role) }) ? 1 : 0
          "#{process}=#{count}"
        end.join(',')
      end

      # Fails when the Procfile and :procfile_process_roles don't name the same processes,
      # so no process silently runs nowhere.
      def validate_procfile_processes!(procfile_name, procfile)
        processes = procfile.scan(/^(#{PROCFILE_PROCESS_NAME}):/).flatten
        mapped_processes = procfile_process_roles.keys

        unmapped = processes - mapped_processes
        validation_error!("#{procfile_name} has processes without roles in :procfile_process_roles: #{unmapped.join(', ')}") if unmapped.any?

        missing = mapped_processes - processes
        validation_error!(":procfile_process_roles has processes that #{procfile_name} lacks: #{missing.join(', ')}") if missing.any?
      end

      private

      def normalize_nodejs_version(version)
        version = version.strip
        # Make sure the versions returned by our Node version manager have the same format
        # as the one in our .nvmrc or .tools-versions:
        #
        # - In .nvmrc, we often document node versions as "1.2.3". But some people use "v1.2.3".
        # - When asking NVM for Node versions, it gives us "v1.2.3".
        # - When asking asdf for Node versions, it gives us "1.2.3" (without the leading "v").
        version.sub(/\A[vV]/, '') # remove leading "v" or "V"
      end

    end
  end
end
