class ManageIQ::Providers::ProxmoxVe::Inventory::Collector::TargetCollection < ManageIQ::Providers::ProxmoxVe::Inventory::Collector
  def initialize(_manager, target)
    super
    parse_targets!
    infer_related_ems_refs!

    # Reset the target cache, so we can access new targets inside
    target.manager_refs_by_association_reset
  end

  def cluster
    @cluster ||= begin
      manager.connect.cluster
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
    return [] if references(:hosts).blank?
    return @nodes if @nodes

    connection = manager.connect
    all_nodes = connection.nodes.list
    @nodes = references(:hosts).map do |host_ref|
      # Find the node in the full list to ensure we have all attributes (maxcpu, etc.)
      # host_ref is the node name (ems_ref)
      all_nodes.find { |n| n.node == host_ref }
    end.compact
  end

  def clusters
    return [] if references(:ems_clusters).blank?
    return @clusters if @clusters

    c_name = cluster_name
    return [] if c_name.nil?

    @clusters = references(:ems_clusters).select { |ref| ref == c_name }.map { cluster }
  end

  def vms
    return [] if references(:vms).blank?
    return @vms if @vms

    connection = manager.connect
    @vms = references(:vms).map do |vm_ref|
      node_id, vmid = vm_ref.split('/')
      begin
        # Get the full VM object directly
        full_vm = connection.vm(node_id, vmid.to_i)
        full_vm
      rescue => e
        _log.warn("Failed to fetch full details for VM #{vmid} on node #{node_id}: #{e.message}")
        nil
      end
    end.compact
  end

  def storages
    return [] if references(:storages).blank?
    return @storages if @storages

    connection = manager.connect
    @storages = references(:storages).map do |storage_ref|
      # Get storages from the first available node
      node = connection.nodes.list.first
      connection.node(node.node).storage.detect { |s| s.storage == storage_ref }
    end.compact
  end

  def templates
    return [] if references(:miq_templates).blank?
    return @templates if @templates

    # Proxmox doesn't have templates in the same way, return empty
    @templates = []
  end

  private

  def parse_targets!
    target.targets.each do |t|
      case t
      when Vm
        add_target!(:vms, t.ems_ref)
      when MiqTemplate
        add_target!(:miq_templates, t.ems_ref)
      when Host
        add_target!(:hosts, t.ems_ref)
      when Storage
        add_target!(:storages, t.ems_ref)
      when EmsCluster
        add_target!(:ems_clusters, t.ems_ref)
      end
    end
  end

  def infer_related_ems_refs!
    # If a VM is targeted, also include its host and cluster
    references(:vms).each do |vm_ref|
      vm = manager.vms.where(:ems_ref => vm_ref).first
      if vm
        add_target!(:hosts, vm.host.ems_ref) if vm.host
        add_target!(:ems_clusters, vm.ems_cluster.ems_ref) if vm.ems_cluster
      end
    end

    # If a host is targeted, include its cluster
    references(:hosts).each do |host_ref|
      host = manager.hosts.where(:ems_ref => host_ref).first
      if host&.ems_cluster
        add_target!(:ems_clusters, host.ems_cluster.ems_ref)
      end
    end
  end
end
