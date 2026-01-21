module ManageIQ::Providers::ProxmoxVe::InfraManager::Vm::Operations::Snapshot
  extend ActiveSupport::Concern

  def raw_create_snapshot(name, desc = nil, memory = false)
    # Proxmox snapshots don't support memory parameter like VMware
    # We'll ignore it for compatibility
    run_command_via_parent(:vm_create_snapshot, :name => name, :desc => desc)
  rescue => err
    create_notification(:vm_snapshot_failure, :error => err.to_s, :snapshot_op => "create")
    raise MiqException::MiqVmSnapshotError, err.to_s
  end

  def raw_remove_snapshot(snapshot_id)
    snapshot = snapshots.find_by(:id => snapshot_id)
    raise _("Requested VM snapshot not found, unable to remove snapshot") unless snapshot

    run_command_via_parent(:vm_remove_snapshot, :snapshot_name => snapshot.name)
  rescue => err
    create_notification(:vm_snapshot_failure, :error => err.to_s, :snapshot_op => "remove")
    raise MiqException::MiqVmSnapshotError, err.to_s
  end

  def raw_revert_to_snapshot(snapshot_id)
    raise MiqException::MiqVmError, unsupported_reason(:revert_to_snapshot) unless supports?(:revert_to_snapshot)

    snapshot = snapshots.find_by(:id => snapshot_id)
    raise _("Requested VM snapshot not found, unable to revert to snapshot") unless snapshot

    run_command_via_parent(:vm_revert_to_snapshot, :snapshot_name => snapshot.name)
  rescue => err
    create_notification(:vm_snapshot_failure, :error => err.to_s, :snapshot_op => "revert")
    raise MiqException::MiqVmSnapshotError, err.to_s
  end

  def raw_remove_all_snapshots
    raise MiqException::MiqVmError, unsupported_reason(:remove_all_snapshots) unless supports?(:remove_all_snapshots)

    run_command_via_parent(:vm_remove_all_snapshots)
  rescue => err
    create_notification(:vm_snapshot_failure, :error => err.to_s, :snapshot_op => "remove_all")
    raise MiqException::MiqVmSnapshotError, err.to_s
  end
end
