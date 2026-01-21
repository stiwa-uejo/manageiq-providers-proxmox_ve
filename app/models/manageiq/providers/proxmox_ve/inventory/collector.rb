class ManageIQ::Providers::ProxmoxVe::Inventory::Collector < ManageIQ::Providers::Inventory::Collector
  def initialize(*)
    require "fog/proxmox"
    super
  end

  def vms_by_node
    @vms_by_node ||= vms.group_by { |vm| vm[:node] }
  end

  def storages_by_node
    @storages_by_node ||= storages.group_by { |storage| storage[:nodes]&.first }
  end

  private

  def connection
    @connection ||= manager.connect
  end

end
