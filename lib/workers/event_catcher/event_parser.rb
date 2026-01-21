module EventParser
  def self.parse_event(task, ems_id)
    {
      :event_type => "PROXMOX_VE_#{task.type.upcase}",
      :source     => 'PROXMOX_VE',
      :ems_ref    => task.upid,
      :timestamp  => Time.at(task.endtime).utc,
      :status     => task.status,
      :vm_id      => task.id,
      :node_id    => task.node_id,
      :user       => task.user,
      :type       => task.type,
      # Instead of task.to_h, just include the task object itself
      :full_data  => {
        :upid        => task.upid,
        :node_id     => task.node_id,
        :status      => task.status,
        :pid         => task.pid,
        :user        => task.user,
        :id          => task.id,
        :type        => task.type,
        :starttime   => task.starttime,
        :endtime     => task.endtime,
        :exitstatus  => task.exitstatus,
        :status_details => task.status_details,
        :log         => task.log
      },
      :ems_id     => ems_id
    }
  end
end
