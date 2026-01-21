module ManageIQ::Providers::ProxmoxVe::InfraManager::Provision::Cloning
  def prepare_for_clone_task
    {
      :name        => get_option(:vm_name),
      :description => get_option(:vm_description),
      :auto_start  => get_option(:vm_auto_start)
    }
  end

  def log_clone_options(clone_options)
    _log.info("PROXMOX: Clone options: #{clone_options.inspect}")
  end

  def start_clone(clone_options)
    _log.info("PROXMOX: Starting clone with options: #{clone_options}")

    connection = source.ext_management_system.connect
    node_id, template_vmid = source.ems_ref.split('/')

    # Get next available VMID from cluster
    new_vmid = connection.cluster.next_vmid

    _log.info("PROXMOX: Cloning #{source.name} to VMID #{new_vmid}")

    # Get template VM and clone it
    template_vm = connection.vm(node_id, template_vmid.to_i)
    clone_result = template_vm.clone(
      newid: new_vmid,
      name: clone_options[:name]
    )

    # Get the cloned VM object
    cloned_vm = connection.vm(node_id, new_vmid)

    # Configure the cloned VM
    if clone_options[:auto_start]
      _log.info("PROXMOX: Starting VM #{clone_options[:name]}")
      cloned_vm.start
    end

    cloned_vm
  end
end
