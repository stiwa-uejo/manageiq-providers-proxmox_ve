require_relative "event_parser"

class EventCatcher
  def initialize(ems, endpoint, authentication, settings, messaging, logger)
    @ems             = ems
    @endpoint        = endpoint
    @authentication  = authentication
    @logger          = logger
    @messaging       = messaging
    @settings        = settings
    @filtered_events = settings.dig("ems", "ems_proxmox_ve", "blacklisted_event_names") || []
    logger.info("#{log_prefix} Filtered events: [#{filtered_events.join(", ")}]")
  end

  def run!
    connection = connect
    notify_started
    logger.info("#{log_prefix} Collecting events...")

    poll_for_events(connection) do |event|
      next if filtered?(event)
      logger.info("#{log_prefix} caught event: [#{event.to_json}]")
      publish_event(event)
    end
  rescue Interrupt
    # Catch SIGINT
  ensure
    notify_stopping
    # connection&.close is not needed - fog-proxmox handles cleanup automatically
  end

  def stop!
  end

  private

  attr_reader :ems, :endpoint, :authentication, :logger, :messaging, :settings, :filtered_events

  def log_prefix
    "MIQ(ManageIQ::Providers::ProxmoxVe::InfraManager::EventCatcher)".freeze
  end

  def connect
    # Return a connection object to your Proxmox API
    # This depends on your fog-proxmox implementation
    require 'fog/proxmox'
    Fog::Proxmox::Compute.new(
      :proxmox_username => authentication["userid"],
      :proxmox_password => authentication["password"],
      :proxmox_url      => "https://#{endpoint["hostname"]}:#{endpoint["port"] || 8006}/api2/json",
      :proxmox_auth_method => 'access_ticket',
      :connection_options  => {:ssl_verify_peer => false}
    )
  end

  def poll_for_events(connection)
    last_task_timestamps = {}

    loop do
      connection.nodes.each do |node|
        node.tasks.each do |task|
          next if last_task_timestamps[task.upid].present?
          next unless task_is_vm_related?(task)
          next unless task.endtime.present?

          event = EventParser.parse_event(task, ems["id"])
          yield event

          last_task_timestamps[task.upid] = task.endtime
        end
      end

      sleep(settings.dig("workers", "worker_base", "event_catcher", "event_catcher_proxmox_ve", "poll") || 20)
    end
  end

  def task_is_vm_related?(task)
    vm_task_types = ['qmstart', 'qmstop', 'qmshutdown', 'qmreboot', 'qmreset', 'qmdestroy', 'qmclone']
    vm_task_types.include?(task.type) && task.id.present?
  end

  def filtered?(event)
    filtered_events.include?(event[:event_type])
  end

  def publish_event(event)
    begin
      messaging_client.publish_topic(
        :service => "manageiq.ems",
        :sender  => ems["id"],
        :event   => event[:event_type],
        :payload => event
      )
    rescue => e
      # For development/testing without a message broker, just log the event
      logger.warn("#{log_prefix} Failed to publish event to messaging system: #{e.message}")
      logger.info("#{log_prefix} Event data (not published): #{event.inspect}")
    end
  end

  def messaging_client
    @messaging_client ||= ManageIQ::Messaging::Client.open(
      messaging.merge(:client_ref => "proxmox-ve-event-catcher-#{ems["id"]}")
    )
  end

  def notify_started
    if ENV.fetch("NOTIFY_SOCKET", nil)
      require 'sd_notify'
      SdNotify.ready
    elsif ENV.fetch("WORKER_HEARTBEAT_FILE", nil)
      heartbeat_to_file
    end
  end

  def notify_stopping
    if ENV.fetch("NOTIFY_SOCKET", nil)
      require 'sd_notify'
      SdNotify.stopping
    end
  end

  def heartbeat_to_file
    heartbeat_file = ENV.fetch("WORKER_HEARTBEAT_FILE")
    File.write(heartbeat_file, heartbeat_timeout)
  end

  def heartbeat_timeout
    Time.now.to_i + (settings.dig("worker_settings", "heartbeat_timeout") || 120)
  end
end
