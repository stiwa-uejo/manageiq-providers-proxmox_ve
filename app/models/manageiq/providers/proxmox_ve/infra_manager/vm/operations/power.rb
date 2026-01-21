module ManageIQ::Providers::ProxmoxVe::InfraManager::Vm::Operations::Power
  extend ActiveSupport::Concern

  def raw_start
    case raw_power_state
    when "paused"
      provider_object.resume
      update!(:raw_power_state => "running")
    else
      provider_object.start
      update!(:raw_power_state => "running")
    end
  end

  def raw_stop
    provider_object.stop
    update!(:raw_power_state => "stopped")
  end

  def raw_shutdown_guest
    provider_object.shutdown
    update!(:raw_power_state => "stopped")
  end

  def raw_reboot_guest
    case raw_power_state
    when "stopped"
      provider_object.start
      update!(:raw_power_state => "running")
    else
      provider_object.reboot
      update!(:raw_power_state => "running")
    end
  end

  def raw_suspend
    provider_object.suspend
    update!(:raw_power_state => "paused")
  end

  def raw_resume
    provider_object.resume
    update!(:raw_power_state => "running")
  end

  def raw_reset
    provider_object.reset
    update!(:raw_power_state => "running")
  end

  def raw_destroy
    provider_object.delete
  end
end
