class ManageIQ::Providers::ProxmoxVe::Inventory::Parser::InfraManager < ManageIQ::Providers::ProxmoxVe::Inventory::Parser
  def parse
    parse_datacenters
    parse_clusters
    parse_hosts
    parse_datastores
    parse_templates
    parse_vms
  end

  private

  def parse_datacenters
    root_folder = persister.ems_folders.build(
      :name    => "Datacenters",
      :type    => "ManageIQ::Providers::ProxmoxVe::InfraManager::Folder",
      :uid_ems => "root",
      :ems_ref => "root",
      :hidden  => false,
      :parent  => nil
    )

    datacenter = persister.ems_folders.build(
      :name    => "Datacenter",
      :uid_ems => "root_dc",
      :ems_ref => "root_dc",
      :type    => "ManageIQ::Providers::ProxmoxVe::InfraManager::Datacenter",
      :parent  => root_folder
    )

    persister.ems_folders.build(
      :name    => "Clusters",
      :ems_ref => "host_folder",
      :uid_ems => "host_folder",
      :type    => "ManageIQ::Providers::ProxmoxVe::InfraManager::Folder",
      :parent  => datacenter
    )

    persister.ems_folders.build(
      :name    => "Vms",
      :ems_ref => "vm_folder",
      :uid_ems => "vm_folder",
      :type    => "ManageIQ::Providers::ProxmoxVe::InfraManager::Folder",
      :parent  => datacenter
    )
  end

  def parse_clusters
    # Create a single cluster representing the Proxmox cluster
    cluster_name = collector.cluster_name
    persister.clusters.build(
      :name    => cluster_name,
      :ems_ref => cluster_name,
      :uid_ems => cluster_name
    )
  end

  def parse_hosts
    cluster_name = collector.cluster_name

    collector.nodes.each do |node|
      vmm_version = get_node_version(node)

      persister.hosts.build(
        :name             => node.node,
        :hostname         => node.node,
        :ipaddress        => node.ip,
        :vmm_version      => vmm_version,
        :vmm_product      => "Proxmox VE",
        :vmm_vendor       => "proxmox_ve",
        :power_state      => node.online? ? "on" : "off",
        :connection_state => node.online? ? "connected" : "disconnected",
        :ems_cluster      => persister.clusters.lazy_find(cluster_name),
        :ems_ref          => node.node,
        :uid_ems          => node.node
      )

      parse_host_hardware(node)
      parse_host_storages(node)
    end
  end

  def parse_host_storages(node)
    collector.storages.each do |storage|
      persister.host_storages.build(
        :host    => persister.hosts.lazy_find(node.node),
        :storage => persister.storages.lazy_find(storage.storage)
      )
    end
  end

  def parse_host_hardware(node)
    cpu_model = "x86_64"
    begin
      detailed_info = node.status
      if detailed_info && detailed_info['cpuinfo']
        cpu_model = detailed_info['cpuinfo']['model']
      end
    rescue => e
      _log.warn("Failed to fetch detailed status for node #{node.node}: #{e.message}")
    end

    persister.host_hardwares.build(
      :host                 => persister.hosts.lazy_find(node.node),
      :cpu_type             => cpu_model,
      :cpu_total_cores      => node.maxcpu || 1,
      :cpu_cores_per_socket => 1,
      :cpu_sockets          => node.maxcpu || 1,
      :memory_mb            => node.maxmem ? (node.maxmem / 1024 / 1024) : 0,
      :disk_capacity        => node.maxdisk
    )
  end

  def parse_datastores
    collector.storages.each do |storage|
      persister.storages.build(
        :name               => storage.storage,
        :store_type         => storage.type,
        :total_space        => storage.total,
        :free_space         => storage.avail,
        :uncommitted        => 0,
        :multiplehostaccess => storage.shared == 1,
        :location           => storage.storage,
        :ems_ref            => storage.storage
      )
    end
  end

  def parse_templates
    cluster_name = collector.cluster_name

    collector.templates.each do |template|
      template_obj = persister.miq_templates.build(
        :name            => template.name,
        :location        => template.node.name,
        :vendor          => "proxmox",
        :template        => true,
        :ems_ref         => "#{template.node.name}/#{template.vmid}",
        :uid_ems         => "#{template.node.name}/#{template.vmid}",
        :host            => persister.hosts.lazy_find(template.node.name),
        :ems_cluster     => persister.clusters.lazy_find(cluster_name),
        :raw_power_state => template.status
      )

      parse_vm_hardware(template, template_obj)
      # parse_vm_disks(template, hardware)
      # parse_template_operating_system(template)
    end
  end

  def parse_vms
    cluster_name = collector.cluster_name

    collector.vms.each do |vm|
      next if vm.template == 1

      os_info = vm.config['ostype'] || 'unknown'
      guest_hostname = get_vm_hostname(vm)
      storage_names = vm.disks.map(&:storage).uniq.compact
      tools_status = parse_tools_status(vm)
      _log.info("Parsing vm #{vm} with status #{vm.status} and qmpstatus: #{vm.qmpstatus}")

      vm_obj = persister.vms.build(
        :name                     => vm.name,
        :location                 => vm.node.name,
        :vendor                   => "proxmox",
        :template                 => false,
        :ems_ref                  => "#{vm.node.name}/#{vm.vmid}",
        :uid_ems                  => "#{vm.node.name}/#{vm.vmid}",
        :raw_power_state          => vm.qmpstatus,
        :host                     => persister.hosts.lazy_find(vm.node.name),
        :ems_cluster              => persister.clusters.lazy_find(cluster_name),
        :description              => vm.config['description'],
        :storages                 => storage_names.map { |name| persister.storages.lazy_find(name) },
        :tools_status             => tools_status,
        :cpu_hot_add_enabled      => vm.config['hotplug']&.include?('cpu') || false,
        :cpu_hot_remove_enabled   => false, # Proxmox doesn't support CPU hot-remove
        :memory_hot_add_enabled   => (vm.config['hotplug']&.include?('memory') && vm.config['numa'].to_i == 1) || false,
        :memory_hot_add_limit     => vm.config['memory']&.to_i, # Max memory is current memory in Proxmox
        :memory_hot_add_increment => nil # Proxmox doesn't have a fixed increment
      )

      hardware = parse_vm_hardware(vm, vm_obj)
      parse_vm_disks(vm, hardware)
      parse_vm_networks(vm, hardware, vm_obj, guest_hostname)
      parse_vm_operating_system(vm_obj, vm, os_info)

      parse_vm_snapshots(vm, vm_obj)
    end
  end

  def parse_tools_status(vm)
    # Check if guest agent is enabled in config
    agent_enabled = vm.config['agent'].to_s == '1'
    return 'toolsNotInstalled' unless agent_enabled

    # If agent is enabled, check if it's actually responding
    osinfo = vm.guest_agent_osinfo

    if osinfo.present?
      'toolsOk' # Guest agent is running and responding
    else
      'toolsNotRunning' # Agent enabled but not responding
    end
  rescue => e
    _log.debug("Could not determine tools status for VM #{vm.name}: #{e.message}")
    'toolsNotInstalled'
  end

  def parse_vm_networks(vm, hardware, vm_obj, guest_hostname)
    ip_addresses = vm.guest_agent_ip_addresses(:ip_type => 'ipv4') || []

    ip_addresses.each do |ip_info|
      network = persister.networks.build(
        :hardware    => hardware,
        :description => "#{ip_info[:interface]} (#{ip_info[:type]})",
        :ipaddress   => ip_info[:ip],
        :ipv6address => nil
      )

      persister.guest_devices.build(
        :hardware        => hardware,
        :uid_ems         => "#{vm.vmid}-#{ip_info[:interface]}",
        :device_name     => ip_info[:interface],
        :device_type     => 'ethernet',
        :controller_type => 'ethernet',
        :address         => ip_info[:mac],
        :network         => network
      )
    end

    # Store hostname as custom attribute if available
    if guest_hostname
      persister.custom_attributes.build(
        :resource => vm_obj,
        :name     => "guest_hostname",
        :value    => guest_hostname
      )
    end
  rescue => e
    # Log at DEBUG level for expected errors (VM not running, guest agent unavailable)
    _log.debug("Could not get network info for VM #{vm.name} (#{vm.vmid}): #{e.message}")
  end

  def parse_vm_disks(vm, hardware)
    disks = vm.disks
    Set.new # Track which storages we've already linked

    disks.each do |disk|
      # Extract size from the size attribute (e.g., "32G" -> 32)
      size_str = disk['size'] || disk.size
      size_bytes = if size_str
                     # Parse size string like "32G" or just "32"
                     size_num = size_str.to_s.gsub(/[GMK]$/i, '').to_i
                     size_num * 1024 * 1024 * 1024
                   end

      controller_type = map_disk_controller_type(disk.disk_id)

      storage_info = get_storage_info(vm, disk.storage)
      thin_provisioned = detect_thin_provisioning(storage_info, disk)

      # Check media type from attributes
      media = disk['media'] || disk.attributes['media']
      if media == 'cdrom'
        device_type = 'cdrom'
        disk_type = 'cdrom'
        mode = nil
      else
        device_type = 'disk'
        disk_type = thin_provisioned ? 'thin' : 'thick'
        mode = 'persistent'
      end

      # Get volid - could be in attributes or as volume_id method
      volid = disk.volume_id || disk['volid'] || disk.attributes['volid']
      format = disk['format'] || disk.format || 'qcow2'

      disk_hash = {
        :hardware        => hardware,
        :device_name     => disk.disk_id,
        :device_type     => device_type,
        :controller_type => controller_type,
        :disk_type       => disk_type,
        :mode            => mode,
        :size            => size_bytes,
        :location        => disk.disk_id,
        :filename        => volid,
        :format          => format,
        :thin            => thin_provisioned
      }

      if disk.storage.present?
        disk_hash[:storage] = persister.storages.lazy_find(disk.storage)
      end

      persister.disks.build(disk_hash)
    end
  rescue => e
    _log.debug("Could not parse disks for VM #{vm.name}: #{e.message}")
  end

  def parse_vm_snapshots(server, vm_data)
    _log.info("Parsing snapshots for VM #{server.name} (#{server.vmid})")

    snapshots = server.snapshots
    _log.info("Found #{snapshots.count} snapshots for VM #{server.name}")

    # Find which snapshot is current
    current_snapshot = snapshots.find { |s| s['name'] == "current" }
    current_parent = current_snapshot&.dig('parent')

    snapshots.each do |snapshot|
      # Skip the "current" pseudo-snapshot
      next if snapshot['name'] == "current"

      parse_snapshot(snapshot, vm_data, current_parent)
    end
  rescue => e
    _log.error("Error parsing snapshots for VM #{server.name}: #{e.message}")
  end

  def parse_snapshot(snapshot, vm_data, current_parent = nil)
    # Build lazy parent reference if parent exists
    parent = nil
    if snapshot['parent'].present?
      parent = persister.snapshots.lazy_find(
        :vm_or_template => vm_data,
        :uid            => snapshot['parent']
      )
    end

    snapshot_data = {
      :uid_ems        => snapshot['name'],
      :uid            => snapshot['name'],
      :ems_ref        => snapshot['name'],
      :parent_uid     => snapshot['parent'],
      :parent         => parent,
      :name           => snapshot['name'],
      :description    => snapshot['description'],
      :create_time    => snapshot['snaptime'] ? Time.at(snapshot['snaptime'].to_i) : nil,
      :current        => snapshot['name'] == current_parent,
      :vm_or_template => vm_data
    }

    _log.info("Creating snapshot: #{snapshot_data[:name]} (current: #{snapshot_data[:current]}, parent: #{snapshot['parent']})")
    persister.snapshots.build(snapshot_data)
  end

  def map_disk_controller_type(disk_id)
    case disk_id.to_s.downcase
    when /^scsi/
      'scsi'
    when /^ide/
      'ide'
    when /^sata/
      'sata'
    when /^nvme/
      'nvme'
    when /^virtio/
      'virtio'
    else
      'scsi'
    end
  end

  def get_storage_info(_vm, storage_name)
    # Find the storage object from the collector's storages
    collector.storages.find { |s| s.storage == storage_name }
  end

  def detect_thin_provisioning(storage_info, disk)
    return false if storage_info.nil?

    storage_type = storage_info.type.to_s.downcase

    case storage_type
    when /lvmthin/, /thin/
      true
    when /dir/, /nfs/, /cifs/, /smb/
      disk.format.to_s.downcase == 'qcow2'
    else
      false
    end
  end

  def parse_vm_hardware(vm, vm_obj)
    persister.hardwares.build(
      :vm_or_template  => vm_obj,
      :cpu_total_cores => vm.cpus || 1,
      :memory_mb       => vm.maxmem ? (vm.maxmem / 1024 / 1024) : 0,
      :disk_capacity   => vm.maxdisk
    )
  end

  def parse_vm_networks(vm, hardware, _vm_obj, _guest_hostname)
    _log.info("Starting to parse networks for VM #{vm.name} (#{vm.vmid})")

    ip_addresses = vm.guest_agent_ip_addresses(:ip_type => 'ipv4') || []
    _log.info("Got #{ip_addresses.count} IP addresses for VM #{vm.name}: #{ip_addresses.inspect}")

    ip_addresses.each do |ip_info|
      _log.info("Creating network for VM #{vm.name}: #{ip_info.inspect}")

      network = persister.networks.build(
        :hardware    => hardware,
        :description => "#{ip_info[:interface]} (#{ip_info[:type]})",
        :ipaddress   => ip_info[:ip],
        :ipv6address => nil
      )

      _log.info("Created network object: #{network.inspect}")

      persister.guest_devices.build(
        :hardware        => hardware,
        :uid_ems         => "#{vm.vmid}-#{ip_info[:interface]}",
        :device_name     => ip_info[:interface],
        :device_type     => 'ethernet',
        :controller_type => 'ethernet',
        :address         => ip_info[:mac],
        :network         => network
      )

      _log.info("Created guest_device for interface #{ip_info[:interface]}")
    end

    _log.info("Finished parsing networks for VM #{vm.name}")
  rescue => e
    _log.debug("Could not parse networks for VM #{vm.name}: #{e.message}")
  end

  def parse_template_operating_system(template)
    persister.operating_systems.build(
      :vm_or_template => persister.miq_templates.lazy_find("#{template.node.name}/#{template.vmid}"),
      :product_name   => "Unknown"
    )
  end

  def parse_vm_operating_system(vm_obj, vm, config_ostype)
    product_name = parse_guest_os(vm, config_ostype)

    persister.operating_systems.build(
      :vm_or_template => vm_obj,
      :product_name   => product_name
    )
  end

  def map_proxmox_os_to_manageiq(proxmox_ostype)
    case proxmox_ostype.to_s.downcase
    # Windows variants
    when 'wxp'
      'windows'
    when 'w2k'
      'windows'
    when 'w2k3'
      'windows_server'
    when 'w2k8'
      'windows_server'
    when 'wvista'
      'windows'
    when 'win7'
      'windows'
    when 'win8'
      'windows'
    when 'win10'
      'windows'
    when 'win11'
      'windows'

    # Linux variants
    when 'l24'
      'linux'
    when 'l26'
      'linux'

    # Unix variants
    when 'solaris'
      'solaris'

    # Default
    when 'other'
      'unknown'
    else
      'unknown'
    end
  end

  def parse_guest_os(vm, config_ostype)
    begin
      # First try to get OS info from guest agent
      osinfo = vm.guest_agent_osinfo

      if osinfo.present?
        # Use the pretty name if available, fallback to name
        return osinfo['pretty-name'] || osinfo['name'] || config_ostype
      end
    rescue => e
      _log.debug("Could not get guest OS info for VM #{vm.name}: #{e.message}")
    end

    # Fallback to config ostype if guest agent not available
    map_proxmox_os_to_manageiq(config_ostype)
  end

  def get_node_version(node)
    version_info = node.version
    return nil if version_info.nil? || version_info.empty?

    version = version_info["version"]
    release = version_info["release"]

    if version && release && version != release
      "#{version} (release #{release})"
    elsif version
      version
    elsif release
      release
    end
  rescue => e
    _log.warn("Failed to get version for node #{node.node}: #{e.message}")
    nil
  end

  def get_vm_hostname(vm)
    hostname = vm.guest_agent_hostname
    _log.info("VM #{vm.name} (#{vm.vmid}): hostname = #{hostname.inspect}")
    hostname
  rescue => e
    _log.debug("Could not get hostname for #{vm.name}: #{e.message}")
    nil # Return nil if unable to get hostname
  end
end
