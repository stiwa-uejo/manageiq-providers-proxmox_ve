class ManageIQ::Providers::ProxmoxVe::InfraManager::Datacenter < EmsFolder
  def self.display_name(number = 1)
    n_('Datacenter (Proxmox VE)', 'Datacenters (Proxmox VE)', number)
  end
end
