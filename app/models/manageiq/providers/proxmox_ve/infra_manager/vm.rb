class ManageIQ::Providers::ProxmoxVe::InfraManager::Vm < ManageIQ::Providers::InfraManager::Vm
  include SupportsFeatureMixin
  include Reconfigure
  include RemoteConsole
  include ManageIQ::Providers::ProxmoxVe::InfraManager::Vm::Operations

  POWER_STATES = {
    "running" => "on",
    "stopped" => "off",
    "paused"  => "suspended"
  }.freeze

  # Declare supported operations
  supports :shutdown_guest do
    _("VM is already powered off") if raw_power_state == "stopped"
  end

  supports :reboot_guest do
    _("VM must be running to reboot") if raw_power_state != "running"
  end

  supports :reset do
    _("VM must be running to reset") if raw_power_state != "running"
  end

  supports :destroy do
    _("VM cannot be deleted while it is running") if raw_power_state == "running"
  end

  supports :terminate do
    unsupported_reason(:control) unless supports?(:control)
  end

  supports :retire do
    unsupported_reason(:control) unless supports?(:control)
  end

  supports :control do
    if template?
      _("The VM is a template")
    elsif retired?
      _("The VM is retired")
    end
  end

  supports :clone do
    _("Only templates can be cloned") unless template?
  end

  # Snapshot support
  supports :snapshots

  supports :snapshot_create do
    _("Cannot create snapshot of a template") if template?
  end

  supports :remove_snapshot do
    _("No snapshots available to remove") unless snapshots.count.positive?
  end

  supports :revert_to_snapshot do
    _("No snapshots available to revert to") unless snapshots.count.positive?
  end

  supports :remove_all_snapshots do
    _("No snapshots available to remove") unless snapshots.count.positive?
  end

  # DDF for snapshot creation
  def params_for_create_snapshot
    {
      :fields => [
        {
          :component  => 'text-field',
          :name       => 'name',
          :id         => 'name',
          :label      => _('Name'),
          :isRequired => true,
          :validate   => [
            {:type => 'required'},
            {
              :type    => 'pattern',
              :pattern => '^[^0-9]*$',
              :message => _('Snapshot name cannot contain numbers')
            }
          ],
        },
        {
          :component => 'textarea',
          :name      => 'description',
          :id        => 'description',
          :label     => _('Description'),
        },
        {
          :component  => 'switch',
          :name       => 'memory',
          :id         => 'memory',
          :label      => _('Snapshot VM memory'),
          :onText     => _('Yes'),
          :offText    => _('No'),
          :isDisabled => current_state != 'on',
          :helperText => _('Snapshotting the memory is only available if the VM is powered on.'),
        },
      ],
    }
  end

  supports :reconfigure do
    if template?
      _("Cannot reconfigure a template")
    elsif !ext_management_system
      _("The VM is not connected to a provider")
    end
  end
  supports :reconfigure_disks
  supports :reconfigure_network_adapters
  supports :reconfigure_disksize

  def has_required_host?
    true
  end

  def self.calculate_power_state(raw_power_state)
    POWER_STATES[raw_power_state] || super
  end

  def self.display_name(number = 1)
    n_('Virtual Machine (Proxmox VE)', 'Virtual Machines (Proxmox VE)', number)
  end

  def provider_object(connection = nil)
    connection ||= ext_management_system.connect
    node_id, vmid = ems_ref.split('/')
    connection.vm(node_id, vmid.to_i)
  end

  # Proxmox-specific methods
  def proxmox_vmid
    ems_ref.split('/').last
  end

  def proxmox_node
    ems_ref.split('/').first
  end

  def show_url
    "/vm/show/#{id}"
  end
  def primary_ip_address
    hardware&.networks&.detect { |n| ipv4_address?(n.ipaddress) }&.ipaddress
  end

  def ipv4_addresses
    hardware&.networks&.select { |n| ipv4_address?(n.ipaddress) }&.map(&:ipaddress) || []
  end

  def ipv6_addresses
    hardware&.networks&.select { |n| ipv6_address?(n.ipaddress) }&.map(&:ipaddress) || []
  end

  def guest_hostname
    custom_attributes.find_by(:name => "guest_hostname")&.value
  end
  def mac_addresses
    hardware.nics.map(&:address).compact
  end

  def ip_addresses
    hardware.nets.map(&:ipaddress).compact
  end

  private

  def ipv4_address?(address)
    address && address.match?(/^\d+\.\d+\.\d+\.\d+$/)
  end

  def ipv6_address?(address)
    address && address.match?(/:/)
  end
end
