class ManageIQ::Providers::ProxmoxVe::InfraManager::Cluster < EmsCluster
  def self.display_name(number = 1)
    n_('Cluster (Proxmox VE)', 'Clusters (Proxmox VE)', number)
  end
end
