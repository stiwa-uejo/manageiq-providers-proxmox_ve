class ManageIQ::Providers::ProxmoxVe::InfraManager::Host < ::Host
  def self.display_name(number = 1)
    n_('Host (Proxmox VE)', 'Hosts (Proxmox VE)', number)
  end

  def provider_object(connection = nil)
    connection ||= ext_management_system.connect
    connection.node(ems_ref)
  end

  def hypervisor_type
    'proxmox_ve'
  end

  # Proxmox-specific methods
  def proxmox_node_name
    ems_ref
  end
end
