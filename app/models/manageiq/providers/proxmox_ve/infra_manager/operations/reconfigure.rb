module ManageIQ::Providers::ProxmoxVe::InfraManager::Operations::Reconfigure
  def vm_reconfigure(vm, spec)
    _log.info("VM Reconfigure spec: #{spec.inspect}")

    with_provider_connection do |connection|
      node_id, vmid = vm.ems_ref.split('/')
      server = connection.vm(node_id, vmid.to_i)

      if spec[:_disk_operations]
        disk_ops = spec.delete(:_disk_operations)
        handle_disk_operations(server, disk_ops, vm)
      end

      unless spec.empty?
        _log.info("Got server: #{server.vmid}, calling update with spec: #{spec.inspect}")
        result = server.update(spec)
        _log.info("Update result: #{result.inspect}")
        result
      end
    end
  end

  private

  def handle_disk_operations(server, disk_ops, vm)
    handle_add_disks(server, disk_ops[:add], vm) if disk_ops[:add]
    handle_resize_disks(server, disk_ops[:resize], vm) if disk_ops[:resize]
    handle_remove_disks(server, disk_ops[:remove], vm) if disk_ops[:remove]
  end

  def handle_add_disks(server, add_disks, vm)
    add_disks.each do |disk_spec|
      _log.info("Adding disk: #{disk_spec.inspect}")

      next_disk_id = get_next_disk_id(server, disk_spec['controller_type'] || 'scsi')
      storage_name = disk_spec['datastore'] || vm.storages.first&.name || 'local-lvm'
      disk_size_gb = "#{disk_spec['disk_size_in_mb'].to_i / 1024}"

      _log.info("Adding disk #{next_disk_id} with size #{disk_size_gb}G on storage #{storage_name}")
      server.add_disk(
        storage:   storage_name,
        size:      "#{disk_size_gb}G",
        disk_type: disk_spec['controller_type'] || 'scsi',
        disk_id:   next_disk_id
      )
    end
  end

  def handle_resize_disks(server, resize_disks, vm)
    resize_disks.each do |disk_spec|
      _log.info("Resizing disk: #{disk_spec.inspect}")

      volume_id = resolve_volume_id(disk_spec, vm)
      if volume_id.blank?
        _log.error("Could not resolve volume ID for disk spec: #{disk_spec.inspect}")
        next
      end

      disk_to_resize = server.config_disks.find { |d| d.volid == volume_id }

      if disk_to_resize
        disk_id = disk_to_resize.id
        new_size_mb = disk_spec['disk_size_in_mb'].to_i
        current_size_gb = disk_to_resize.disk_size.to_i
        current_size_mb = current_size_gb * 1024

        if new_size_mb <= current_size_mb
          _log.warn("Cannot shrink disk #{disk_id} (current: #{current_size_mb}MB, requested: #{new_size_mb}MB)")
          next
        end

        size_increase_gb = (new_size_mb - current_size_mb) / 1024.0
        size_param = "+#{size_increase_gb.ceil}G"

        _log.info("Extending disk #{disk_id} (#{volume_id}) by #{size_param}")
        server.resize_disk(disk_id: disk_id, size: size_param)
      else
        _log.error("Could not find disk with volume ID #{volume_id} in server config")
        _log.info("Available disks: #{server.config_disks.map { |d| "#{d.id} => #{d.volid}" }.join(', ')}")
      end
    end
  end

  def handle_remove_disks(server, remove_disks, vm)
    remove_disks.each do |disk_spec|
      _log.info("Removing disk: #{disk_spec.inspect}")

      volume_id = resolve_volume_id(disk_spec, vm)
      if volume_id.blank?
        _log.error("Could not resolve volume ID for disk spec: #{disk_spec.inspect}")
        next
      end

      disk_to_remove = server.config_disks.find { |d| d.volid == volume_id }

      if disk_to_remove
        disk_id = disk_to_remove.id
        _log.info("Found disk ID #{disk_id} for volume #{volume_id}, removing...")
        server.remove_disk(disk_id)
      else
        _log.error("Could not find disk with volume ID #{volume_id} in server config")
        _log.info("Available disks: #{server.config_disks.map { |d| "#{d.id} => #{d.volid}" }.join(', ')}")
      end
    end
  end

  def get_next_disk_id(server, controller_type = 'scsi')
    existing_disks = server.config_disks.select { |d| d.id.start_with?(controller_type) }
    max_id = existing_disks.map { |d| d.id.scan(/\d+/).first.to_i }.max || -1
    "#{controller_type}#{max_id + 1}"
  end

  def resolve_volume_id(disk_spec, vm)
    volume_id = disk_spec['disk_name']
    return volume_id if volume_id.present?

    # Fallback: try to resolve from ManageIQ disk ID (e.g. "disk123")
    if disk_spec['id']&.start_with?('disk')
      disk_db_id = disk_spec['id'].sub('disk', '').to_i
      disk_record = vm.disks.find_by(:id => disk_db_id)
      return disk_record&.filename
    end

    nil
  end
end
