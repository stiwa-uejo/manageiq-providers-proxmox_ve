module ManageIQ::Providers::ProxmoxVe::InfraManager::Vm::Operations
  extend ActiveSupport::Concern

  included do
    include Power
    include Snapshot
  end

  def run_command_via_parent(verb, options = {})
    ext_management_system.send(verb, self, options)
  end
end
