class ManageIQ::Providers::ProxmoxVe::InfraManager::EventCatcher::Stream
  class ProviderUnreachable < ManageIQ::Providers::BaseManager::EventCatcher::Runner::TemporaryFailure
  end

  def initialize(ems, options = {})
    @ems = ems
    @stop_polling = false
    @poll_sleep = options[:poll_sleep] || 20.seconds
    @last_task_timestamps = {}
    _log.debug("ProxmoxVe Event Stream initialized with poll_sleep: #{@poll_sleep}")
  end

  def start
    @stop_polling = false
    _log.debug("ProxmoxVe Event Stream started")
  end

  def stop
    @stop_polling = true
    _log.debug("ProxmoxVe Event Stream stopped")
  end

  def poll
    _log.info("Starting ProxmoxVe event polling")
    @ems.with_provider_connection do |connection|
      catch(:stop_polling) do
        loop do
          _log.debug("ProxmoxVe polling iteration starting")
          throw :stop_polling if @stop_polling

          # Poll tasks from the cluster
          _log.debug("ProxmoxVe polling cluster tasks")
          poll_cluster_tasks(connection.cluster) do |event|
            _log.debug("ProxmoxVe yielding event: #{event.inspect}")
            yield event
          end

          _log.debug("ProxmoxVe polling iteration complete, sleeping for #{@poll_sleep}")
          sleep @poll_sleep
        end
      rescue => exception
        _log.error("ProxmoxVe event polling error: #{exception.message}")
        _log.error("ProxmoxVe error backtrace: #{exception.backtrace.join("\n")}")
        raise ProviderUnreachable, exception.message
      end
    end
  end

  private

  def poll_cluster_tasks(cluster)
    tasks = cluster.tasks
    _log.debug("ProxmoxVe cluster has #{tasks.count} total tasks")

    tasks.each do |task|
      _log.debug("ProxmoxVe processing task: upid=#{task.upid}, type=#{task.type}, id=#{task.id}, status=#{task.status}")

      # Skip tasks we've already seen or that are too old
      if already_processed?(task)
        _log.debug("ProxmoxVe task #{task.upid} already processed, skipping")
        next
      end

      # Only process VM-related tasks
      unless vm_related_task?(task)
        _log.debug("ProxmoxVe task #{task.upid} is not a VM-related task (type: #{task.type}), skipping")
        next
      end

      # Convert task to event format
      event = task_to_event(task)
      unless event
        _log.debug("ProxmoxVe task #{task.upid} could not be converted to event (endtime missing?), skipping")
        next
      end

      _log.info("ProxmoxVe caught event from task: #{task.upid}, type: #{task.type}, vm_id: #{task.id}")
      yield event

      # Mark this task as processed
      mark_processed(task)
    end
  end

  def vm_related_task?(task)
    vm_task_types = event_handling_config.dig(:event_groups, :vm_operational, :task_types) ||
                    event_handling_config.dig(:event_groups, :vm_reconfigured, :task_types) ||
                    []
    is_vm_task = vm_task_types.include?(task.type) && task.id.present?
    #_log.info("ProxmoxVe vm_related_task? task.type=#{task.type}, task.id=#{task.id}, result=#{is_vm_task}")
    is_vm_task
  end

  def task_to_event(task)
    unless task.endtime.present?
      _log.debug("ProxmoxVe task #{task.upid} has no endtime, skipping")
      return nil
    end

    event = {
      :id        => task.upid,
      :name      => task.type,
      :timestamp => Time.at(task.endtime).utc,
      :status    => task.status,
      :vm_id     => task.id,
      :node_id   => task.node,
      :user      => task.user,
      :type      => task.type,
      :full_data => {
        :upid           => task.upid,
        :node_id        => task.node,
        :status         => task.status,
        :user           => task.user,
        :id             => task.id,
        :type           => task.type,
        :starttime      => task.starttime,
        :endtime        => task.endtime,
      }
    }

    _log.debug("ProxmoxVe created event hash: #{event.inspect}")
    event
  end

  def already_processed?(task)
    result = @last_task_timestamps[task.upid].present?
    _log.debug("ProxmoxVe already_processed? upid=#{task.upid}, result=#{result}")
    result
  end

  def mark_processed(task)
    @last_task_timestamps[task.upid] = task.endtime
    _log.debug("ProxmoxVe marked task as processed: #{task.upid}")
  end

  def _log
    $log
  end

  def event_handling_config
    @event_handling_config ||= Settings.dig(:ems, :ems_proxmox_ve, :event_handling) || {}
  end
end
