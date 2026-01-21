class ManageIQ::Providers::ProxmoxVe::InfraManager::Folder < EmsFolder
  def self.display_name(number = 1)
    n_('Folder (Proxmox VE)', 'Folders (Proxmox VE)', number)
  end
end
