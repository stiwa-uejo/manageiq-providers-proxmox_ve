class ManageIQ::Providers::ProxmoxVe::InfraManager::EventCatcher::Runner < ManageIQ::Providers::BaseManager::EventCatcher::Runner
  def stop_event_monitor
    _log.info("ProxmoxVe event monitor stopping")
    event_monitor_handle.stop
  end

  def monitor_events
    _log.info("ProxmoxVe monitor_events started")
    event_monitor_handle.start
    event_monitor_running
    _log.info("ProxmoxVe event monitor running, beginning to poll")
    event_monitor_handle.poll do |event|
      _log.info("ProxmoxVe runner received event from queue: #{event.inspect}")
      @queue.enq event
    end
  ensure
    _log.info("ProxmoxVe monitor_events ensure block, stopping event monitor")
    stop_event_monitor
  end

  def queue_event(event)
    _log.info("ProxmoxVe queueing event: type=[#{event[:type]}] vm_id=[#{event[:vm_id]}] node_id=[#{event[:node_id]}]")
    _log.info "#{log_prefix} Caught event [#{event[:type]}] for VM [#{event[:vm_id]}]"
    event_hash = ManageIQ::Providers::ProxmoxVe::InfraManager::EventParser.event_to_hash(event, @cfg[:ems_id])
    EmsEvent.add_queue('add', @cfg[:ems_id], event_hash)
    _log.info("ProxmoxVe event added to queue")
  end

  private

  def event_monitor_handle
    @event_monitor_handle ||= begin
      _log.info("ProxmoxVe creating event monitor handle")
      self.class.module_parent::Stream.new(
        @ems,
        :poll_sleep => worker_settings[:poll]
      )
    end
  end
end
