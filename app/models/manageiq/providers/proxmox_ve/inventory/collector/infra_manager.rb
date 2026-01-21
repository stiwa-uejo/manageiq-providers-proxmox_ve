class ManageIQ::Providers::ProxmoxVe::Inventory::Collector::InfraManager < ManageIQ::Providers::ProxmoxVe::Inventory::Collector
  def cluster
    @cluster ||= begin
      connection.cluster
    rescue => e
      _log.error("Failed to collect cluster: #{e.message}")
      nil
    end
  end

  def cluster_name
    @cluster_name ||= begin
      cluster&.name || 'default'
    rescue => e
      _log.warn("Failed to get cluster name: #{e.message}")
      'default'
    end
  end

  def nodes
    @nodes ||= begin
      connection.nodes.list
    rescue => e
      _log.error("Failed to collect nodes: #{e.message}")
      []
    end
  end

  def vms
    @vms ||= begin
      all_vms = []
      nodes.each do |node|
        begin
          # Get VMs on this node
          node_vms = connection.node(node.node).vms

          # Fetch each VM individually to get full config
          node_vms.each do |vm|
            begin
              # Get the full VM object with config
              full_vm = connection.vm(node.node, vm.vmid)
              all_vms << full_vm
            rescue => e
              _log.warn("Failed to fetch full details for VM #{vm.vmid} on node #{node.node}: #{e.message}")
              # Fallback to the basic VM object if full fetch fails
              all_vms << vm
            end
          end
        rescue => e
          _log.warn("Failed to collect VMs from node #{node.node}: #{e.message}")
        end
      end
      all_vms
    rescue => e
      _log.error("Failed to collect VMs: #{e.message}")
      []
    end
  end

  def containers
    @containers ||= begin
      all_containers = []
      nodes.each do |node|
        begin
          node_containers = connection.node(node.node).containers
          all_containers.concat(node_containers)
        rescue => e
          _log.warn("Failed to collect containers from node #{node.node}: #{e.message}")
        end
      end
      all_containers
    rescue => e
      _log.error("Failed to collect containers: #{e.message}")
      []
    end
  end

  def storages
    @storages ||= begin
      all_storages = []
      nodes.each do |node|
        begin
          node_storages = connection.node(node.node).storage
          all_storages.concat(node_storages)
        rescue => e
          _log.warn("Failed to collect storages from node #{node.node}: #{e.message}")
        end
      end

      # Also get cluster-wide storage resources
      begin
        cluster_storages = connection.cluster.resources(type: 'storage')
        all_storages.concat(cluster_storages)
      rescue => e
        _log.warn("Failed to collect cluster storages: #{e.message}")
      end

      # Remove duplicates based on storage name
      all_storages.uniq { |storage| storage.storage || storage['storage'] }
    rescue => e
      _log.error("Failed to collect storages: #{e.message}")
      []
    end
  end

  def templates
    @templates ||= begin
      all_templates = []
      nodes.each do |node|
        begin
          # Get all VMs on this node
          node_vms = connection.node(node.node).vms

          # Filter templates (template attribute == 1)
          node_vms.select { |vm| vm.template == 1 }.each do |template|
            begin
              # Get the full template object with config
              full_template = connection.vm(node.node, template.vmid)
              all_templates << full_template
            rescue => e
              _log.warn("Failed to fetch full details for template #{template.vmid} on node #{node.node}: #{e.message}")
              # Fallback to the basic template object if full fetch fails
              all_templates << template
            end
          end
        rescue => e
          _log.warn("Failed to collect templates from node #{node.node}: #{e.message}")
        end
      end
      all_templates
    rescue => e
      _log.error("Failed to collect templates: #{e.message}")
      []
    end
  end

  def snapshots
    @snapshots ||= begin
      all_snapshots = []
      vms.each do |vm|
        begin
          vm_snapshots = vm.snapshots
          all_snapshots.concat(vm_snapshots)
        rescue => e
          _log.warn("Failed to collect snapshots for VM #{vm.vmid}: #{e.message}")
        end
      end
      all_snapshots
    rescue => e
      _log.error("Failed to collect snapshots: #{e.message}")
      []
    end
  end
end
