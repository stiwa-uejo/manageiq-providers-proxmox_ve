class ManageIQ::Providers::ProxmoxVe::InfraManager::Template < ManageIQ::Providers::InfraManager::Template
  supports :provisioning do
    if ext_management_system
      ext_management_system.unsupported_reason(:provisioning)
    else
      _("Template is not connected to a provider")
    end
  end

  supports :terminate
  supports :rename

  def self.display_name(number = 1)
    n_('Template (Proxmox VE)', 'Templates (Proxmox VE)', number)
  end

  def provider_object(connection = nil)
    connection ||= ext_management_system.connect
    node_id, vmid = ems_ref.split('/')
    connection.servers.get(vmid, node_id: node_id)
  end

  def proxmox_vmid
    ems_ref.split('/').last
  end

  def proxmox_node
    ems_ref.split('/').first
  end
end
