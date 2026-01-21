class ManageIQ::Providers::ProxmoxVe::Inventory < ManageIQ::Providers::Inventory
  def self.parser_classes_for(ems, target)
    case target
    when InventoryRefresh::TargetCollection
      [ManageIQ::Providers::ProxmoxVe::Inventory::Parser::InfraManager]
    else
      super
    end
  end
end
