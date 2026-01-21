class ManageIQ::Providers::ProxmoxVe::InfraManager::MetricsCollectorWorker < ManageIQ::Providers::BaseManager::MetricsCollectorWorker
  self.default_queue_name = "proxmox_ve"

  def friendly_name
    @friendly_name ||= "C&U Metrics Collector for ManageIQ::Providers::ProxmoxVe"
  end
end
