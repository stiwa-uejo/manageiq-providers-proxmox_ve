class ManageIQ::Providers::ProxmoxVe::InfraManager < ManageIQ::Providers::InfraManager
  include Operations::Snapshots
  include Operations::Reconfigure

  supports :create
  supports :snapshots
  supports :provisioning

  def allow_targeted_refresh?
    true
  end

  # Form schema for creating/editing a provider, it should follow the DDF specification
  # For more information check the DDF documentation at: https://data-driven-forms.org
  #
  # If for some reason some fields should not be included in the submitted data, there's
  # a `skipSubmit` flag. This is useful for components that provide local-only behavior,
  # like the validate-provider-credentials or protocol-selector.
  #
  # There's validation built on top on these fields in the API, so if some field isn't
  # specified here, the API endpoint won't allow the request to go through.
  # Make sure you don't dot-prefix match any field with any other field, because it can
  # confuse the validation. For example you should not have `x` and `x.y` fields at the
  # same time.
  def self.params_for_create
    {
      :fields => [
        {
          :component => 'sub-form',
          :name      => 'endpoints-subform',
          :title     => _('Endpoints'),
          :fields    => [
            {
              :component              => 'validate-provider-credentials',
              :name                   => 'authentications.default.valid',
              :skipSubmit             => true,
              :validationDependencies => %w[type zone_id provider_region],
              :fields                 => [
                {
                  :component    => "select",
                  :id           => "endpoints.default.verify_ssl",
                  :name         => "endpoints.default.verify_ssl",
                  :label        => _("SSL verification"),
                  :dataType     => "integer",
                  :isRequired   => true,
                  :initialValue => OpenSSL::SSL::VERIFY_PEER,
                  :options      => [
                    {
                      :label => _('Do not verify'),
                      :value => OpenSSL::SSL::VERIFY_NONE,
                    },
                    {
                      :label => _('Verify'),
                      :value => OpenSSL::SSL::VERIFY_PEER,
                    },
                  ]
                },
                {
                  :component  => "text-field",
                  :name       => "endpoints.default.hostname",
                  :label      => _("Hostname (or IPv4 or IPv6 address)"),
                  :isRequired => true,
                  :validate   => [{:type => "required"}],
                },
                {
                  :component    => "text-field",
                  :name         => "endpoints.default.port",
                  :label        => _("API Port"),
                  :type         => "number",
                  :initialValue => 8006,
                  :isRequired   => true,
                  :validate     => [{:type => "required"}]
                },
                {
                  :component  => "text-field",
                  :name       => "authentications.default.userid",
                  :label      => "Username",
                  :isRequired => true,
                  :validate   => [{:type => "required"}]
                },
                {
                  :component  => "password-field",
                  :name       => "authentications.default.password",
                  :label      => "Password",
                  :type       => "password",
                  :isRequired => true,
                  :validate   => [{:type => "required"}]
                },
              ]
            }
          ]
        }
      ]
    }
  end

  def self.verify_credentials(args)
    # Verify the credentials without having an actual record created.
    # This method is being called from the UI upon validation when adding/editing a provider via DDF
    # Ideally it should pass the args with some kind of mapping to the connect method
    hostname = args.dig("endpoints", "default", "hostname")
    port = args.dig("endpoints", "default", "port") || 8006
    userid = args.dig("authentications", "default", "userid")
    password = args.dig("authentications", "default", "password")

    userid = "#{userid}@pam" unless userid.include?('@')
    password = ManageIQ::Password.try_decrypt(password)

    verify_ssl = args.dig("endpoints", "default", "verify_ssl") != OpenSSL::SSL::VERIFY_NONE

    # Attempt to connect and validate
    connection = raw_connect(hostname, port, userid, password, verify_ssl)
    validate_connection(connection)
  rescue => err
    raise MiqException::MiqInvalidCredentialsError, "Invalid credentials: #{err.message}"
  end

  def verify_credentials(auth_type = 'access_ticket', _options = {})
    with_provider_connection(:type => auth_type) do |connection|
      self.class.validate_connection(connection)
    end
    true
  rescue => err
    raise MiqException::MiqInvalidCredentialsError, "Invalid credentials: #{err.message}"
  end

  def connect(options = {})
    auth_type = options[:auth_type] || 'default'

    raise MiqException::MiqHostError, "No credentials defined" if missing_credentials?(auth_type)

    auth = authentication_type(auth_type)
    userid = auth.userid
    userid = "#{userid}@pam" unless userid.include?('@')
    password = ManageIQ::Password.try_decrypt(auth.password)

    self.class.raw_connect(hostname, port, userid, password, verify_ssl?)
  end

  def self.validate_connection(connection)
    connection.nodes.list
  rescue => err
    raise MiqException::MiqInvalidCredentialsError, "Connection validation failed: #{err.message}"
  end

  def self.hostname_required?
    true
  end

  def self.raw_connect(hostname, port, userid, password, verify_ssl = true)
    require 'proxmox'

    Proxmox::Client.new(
      host: hostname,
      port: port,
      username: userid,
      password: password,
      verify_ssl: verify_ssl
    )
  end

  def self.ems_type
    @ems_type ||= "proxmox_ve".freeze
  end

  def self.description
    @description ||= "Proxmox Ve".freeze
  end

  def self.event_monitor_class
    self::EventCatcher
  end

  def self.refresh_worker_class
    self::RefreshWorker
  end

  def event_target_parser_class
    ManageIQ::Providers::ProxmoxVe::InfraManager::EventTargetParser
  end

  def self.provider_category
    "proxmox_ve"
  end

  def self.provision_class(_via = nil)
    self::Provision
  end

  def self.provision_workflow_class
    self::ProvisionWorkflow
  end

  def remote_console_acquire_ticket(vm, userid, originating_server, protocol = 'vnc')
    actual_protocol = protocol.to_s == 'html5' ? 'vnc' : protocol.to_s

    unless actual_protocol == 'vnc'
      raise(MiqException::RemoteConsoleNotSupportedError,
            "#{protocol} remote console is not supported")
    end

    node_id, vmid = vm.ems_ref.split('/')

    with_provider_connection do |connection|
      vm_obj = connection.vm(node_id, vmid.to_i)

      vnc_data = vm_obj.start_console(generate_password: true)
      _log.info("Proxmox VNC data: #{vnc_data.inspect}")

      ticket = vnc_data['ticket']
      port = vnc_data['port']
      # Get node for IP address
      node = connection.node(node_id)
      node_status = node.status
      host_address = node.ip || node_id
      host_port    = vnc_data['port'].to_i

      _log.info("Proxmox Console Debug: node_id=#{node_id}, node.ip=#{node.ip}, host_address=#{host_address}, host_port=#{host_port}")
      _log.info("Proxmox Console Debug: ticket=#{ticket}, password=#{vnc_data['password']}, cert=#{vnc_data['cert']}")

      SystemConsole.force_vm_invalid_token(vm.id)
      console_args = {
        :user       => User.find_by(:userid => userid),
        :vm_id      => vm.id,
        :protocol   => 'vnc',
        :secret     => vnc_data['password'],
        :url_secret => SecureRandom.hex,
        :ssl        => false
      }

      SystemConsole.launch_proxy_if_not_local(console_args, originating_server, host_address, host_port)
    end
  rescue => err
    _log.error("VNC ticket error: #{err}")
    _log.error(err.backtrace.join("\n"))
    raise MiqException::RemoteConsoleNotSupportedError, err.message
  end

  def native_console_connection(vm, userid, originating_server, protocol = 'vnc')
    remote_console_acquire_ticket(vm, userid, originating_server, protocol)
  end

  private

  def verify_ssl?
    ep = default_endpoint
    return true if ep.nil? || ep.verify_ssl.nil?

    ep.verify_ssl != OpenSSL::SSL::VERIFY_NONE
  end
end
