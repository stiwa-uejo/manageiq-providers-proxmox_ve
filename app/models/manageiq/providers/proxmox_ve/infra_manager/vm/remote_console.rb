module ManageIQ::Providers::ProxmoxVe::InfraManager::Vm::RemoteConsole
  extend ActiveSupport::Concern

  included do
    supports :html5_console do
      if current_state != "on"
        _("The web-based HTML5 console is not available because the VM is not powered on")
      end
    end

    supports :vmrc_console do
      _("VMRC console not available for Proxmox VMs")
    end

    supports :native_console do
      _("Native console not available for Proxmox VMs")
    end

    supports :launch_html5_console do
      unsupported_reason(:html5_console)
    end
  end

  def console_supported?(type)
    return false if current_state != "on"
    # Accept both :html5 (ManageIQ's protocol) and 'vnc' (Proxmox's protocol)
    [:html5, 'html5', :vnc, 'vnc'].include?(type)
  end

  def validate_remote_console_acquire_ticket(protocol, options = {})
    # Normalize protocol - ManageIQ uses :html5, we use VNC
    normalized_protocol = normalize_protocol(protocol)

    raise(MiqException::RemoteConsoleNotSupportedError,
          "#{protocol} remote console requires the VM to be running") unless current_state == "on"

    raise(MiqException::RemoteConsoleNotSupportedError,
          "#{protocol} remote console is not supported on #{name}") unless console_supported?(protocol)

    options[:check_if_running] = true unless options.key?(:check_if_running)
    raise(MiqException::RemoteConsoleNotSupportedError,
          "#{protocol} remote console requires the VM to be registered with a management system") if options[:check_if_running] && !ext_management_system
  end

  def remote_console_acquire_ticket(userid, originating_server, protocol)
    validate_remote_console_acquire_ticket(protocol)

    # Normalize protocol before passing to provider
    normalized_protocol = normalize_protocol(protocol)

    ext_management_system.remote_console_acquire_ticket(self, userid, originating_server, normalized_protocol)
  end

  def native_console_connection(userid, originating_server, protocol)
    validate_remote_console_acquire_ticket(protocol, :check_if_running => false)

    # Normalize protocol before passing to provider
    normalized_protocol = normalize_protocol(protocol)

    ext_management_system.native_console_connection(self, userid, originating_server, normalized_protocol)
  end

  def remote_console_acquire_ticket_queue(protocol, userid)
    task_opts = {
      :action => "Acquire Remote Console Ticket for #{name}",
      :userid => userid
    }

    queue_opts = {
      :class_name  => self.class.name,
      :instance_id => id,
      :method_name => 'remote_console_acquire_ticket',
      :priority    => MiqQueue::HIGH_PRIORITY,
      :role        => 'ems_operations',
      :zone        => my_zone,
      :args        => [userid, MiqServer.my_server.id, protocol]
    }

    MiqTask.generic_action_with_callback(task_opts, queue_opts)
  end

  private

  def normalize_protocol(protocol)
    # ManageIQ uses :html5 for web-based consoles
    # Proxmox uses VNC, so we normalize :html5 to :vnc
    protocol = protocol.to_s if protocol.is_a?(Symbol)
    protocol == 'html5' ? 'vnc' : protocol
  end
end
