module ManageIQ::Providers::ProxmoxVe::InfraManager::EventParser
  def self.event_to_hash(event, ems_id)
    _log.info("ProxmoxVe EventParser.event_to_hash called with event: #{event.inspect}")

    event_hash = {
      :event_type => "PROXMOX_VE",
      :source     => 'PROXMOX_VE',
      :ems_ref    => event[:id],
      :timestamp  => event[:timestamp],
      :full_data  => event,
      :ems_id     => ems_id
    }

    _log.info("ProxmoxVe EventParser created base event_hash with type: #{event_hash[:event_type]}")

    # Parse VM-related events
    if event[:vm_id].present?
      _log.info("ProxmoxVe EventParser parsing VM event for vm_id: #{event[:vm_id]}")
      parse_vm_event!(event, event_hash)
    else
      _log.info("ProxmoxVe EventParser event has no vm_id, skipping VM parsing")
    end

    _log.info("ProxmoxVe EventParser returning event_hash: #{event_hash.inspect}")
    event_hash
  end

  private

  def self.parse_vm_event!(event, event_hash)
    vm_ems_ref = "#{event[:node_id]}/#{event[:vm_id]}"
    _log.info("ProxmoxVe EventParser setting vm_ems_ref: #{vm_ems_ref}")

    event_hash[:vm_ems_ref] = vm_ems_ref
    event_hash[:vm_uid_ems] = vm_ems_ref
  end

  def self._log
    $log
  end
end
