module ManageIQ::Providers::ProxmoxVe::InfraManager::Operations::Snapshots
  def vm_create_snapshot(vm, options = {})
    with_provider_connection do |connection|
      vm_obj = vm.provider_object(connection)

      vm_obj.create_snapshot(
        name: options[:name],
        description: options[:desc] || options[:description]
        # Note: vmstate/memory snapshots handled by Proxmox automatically if VM is running
      )
    end
  end

  def vm_remove_snapshot(vm, options = {})
    with_provider_connection do |connection|
      vm_obj = vm.provider_object(connection)
      vm_obj.delete_snapshot(options[:snapshot_name])
    end
  end

  def vm_revert_to_snapshot(vm, options = {})
    with_provider_connection do |connection|
      vm_obj = vm.provider_object(connection)
      vm_obj.rollback_snapshot(options[:snapshot_name])
    end
  end

  def vm_remove_all_snapshots(vm, _options = {})
    with_provider_connection do |connection|
      vm_obj = vm.provider_object(connection)
      snapshots = vm_obj.snapshots

      snapshots.each do |snapshot|
        next if snapshot['name'] == "current"
        vm_obj.delete_snapshot(snapshot['name'])
      end
    end
  end
end
