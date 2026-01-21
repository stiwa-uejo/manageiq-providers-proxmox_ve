class ManageIQ::Providers::ProxmoxVe::InfraManager::Storage < Storage
  # def self.display_name(number = 1)
  #   n_('Storage (Proxmox VE)', 'Storages (Proxmox VE)', number)
  # end

  # def provider_object(connection = nil)
  #   connection ||= ext_management_system.connect
  #   # Get storage by storage ID
  #   connection.storages.get(ems_ref)
  # end

  # # Proxmox-specific methods
  # def proxmox_storage_type
  #   store_type
  # end

  # def proxmox_content_types
  #   # This would contain what types of content this storage supports
  #   # e.g., "images,iso,backup,vztmpl"
  #   nil
  # end
end
