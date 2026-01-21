class ManageIQ::Providers::ProxmoxVe::InfraManager::Provision < MiqProvision
  include ManageIQ::Providers::ProxmoxVe::InfraManager::Provision::Cloning

  def destination_type
    "Vm"
  end

  def destination_class
    ManageIQ::Providers::ProxmoxVe::InfraManager::Vm
  end

  def dest_name
    get_option(:vm_name) || get_option(:vm_target_name)
  end

  def source_type
    "template"
  end

  def request_type
    "template"
  end

  def after_initialize
    super
    if options[:src_ids].blank? && options[:src_vm_id].present?
      options[:src_ids] = [0]
      save! if persisted?
    end
  end

  def get_value(field)
    return field unless field.respond_to?(:to_sym)

    options[field.to_sym] || options[field.to_s]
  end

  def set_template_and_networking
    _log.info("PROXMOX: Skipping set_template_and_networking (not needed for Proxmox)")
  end

  def set_static_ip_address
    _log.info("PROXMOX: Skipping set_static_ip_address (not needed for Proxmox)")
  end

  def get_hostname(dest_vm_name)
    hostname_cleanup(dest_vm_name || dest_name)
  end

  def create_destination
    _log.info("PROXMOX: Starting create_destination for VM: #{dest_name}")
    clone_options = prepare_for_clone_task
    log_clone_options(clone_options)

    cloned_vm = start_clone(clone_options)

    _log.info("PROXMOX: Clone completed successfully")
    _log.info("PROXMOX: Cloned VM result: #{cloned_vm.inspect}")

    new_vm_id = extract_vm_id(cloned_vm)
    _log.info("PROXMOX: Starting SYNCHRONOUS EMS refresh")

    perform_refresh
    _log.info("PROXMOX: Searching for VM with name='#{dest_name}', proxmox_id='#{new_vm_id}'")

    dest_vm = find_destination_vm(new_vm_id)

    if dest_vm
      finalize_destination(dest_vm)
    else
      handle_vm_not_found
    end
  rescue => err
    handle_creation_error(err)
  end

  private

  def extract_vm_id(cloned_vm)
    if cloned_vm.respond_to?(:vmid)
      new_vm_id = cloned_vm.vmid
      _log.info("PROXMOX: New VM ID from Proxmox: #{new_vm_id}")
    elsif cloned_vm.respond_to?(:identity)
      new_vm_id = cloned_vm.identity
      _log.info("PROXMOX: New VM ID from identity: #{new_vm_id}")
    end
    new_vm_id
  end

  def perform_refresh
    refresher_class = source.ext_management_system.class.const_get(:Refresher)
    refresher = refresher_class.new([source.ext_management_system])
    refresher.refresh
    _log.info("PROXMOX: Synchronous refresh completed successfully")
  rescue => refresh_error
    _log.error("PROXMOX: Refresh failed: #{refresh_error.message}")
  end

  def find_destination_vm(new_vm_id)
    dest_vm = nil
    max_attempts = 5

    max_attempts.times do |i|
      attempt = i + 1
      _log.info("PROXMOX: Search attempt #{attempt}/#{max_attempts}")

      source.ext_management_system.reload
      dest_vm = source.ext_management_system.vms.find_by(:name => dest_name)
      dest_vm ||= source.ext_management_system.vms.find_by(:ems_ref => new_vm_id.to_s) if new_vm_id

      if dest_vm
        _log.info("PROXMOX: Found destination VM: #{dest_vm.name} (ID: #{dest_vm.id})")
        break
      end

      log_vm_search_failure(attempt, max_attempts)
      sleep(3) if attempt < max_attempts
    end

    dest_vm
  end

  def log_vm_search_failure(attempt, max_attempts)
    available_vms = source.ext_management_system.vms.order(:created_on).last(5).pluck(:name, :ems_ref, :created_on)
    _log.info("PROXMOX: VM not found. Available VMs: #{available_vms.inspect}")
    _log.info("PROXMOX: Waiting 3 seconds before retry...") if attempt < max_attempts
  end

  def finalize_destination(dest_vm)
    self.destination = dest_vm
    _log.info("PROXMOX: Destination set successfully: #{dest_vm.name} (ID: #{dest_vm.id})")
    _log.info("PROXMOX: Setting provision state to finished")
    update!(:state => "finished")
    _log.info("PROXMOX: Signaling provisioning completion")
    signal :post_create_destination
  end

  def handle_vm_not_found
    all_vm_names = source.ext_management_system.vms.pluck(:name, :ems_ref)
    _log.error("PROXMOX: Could not find VM '#{dest_name}' after synchronous refresh")
    raise MiqException::MiqProvisionError,
          "Could not find destination VM '#{dest_name}' after cloning and refresh. " \
          "Available VMs: #{all_vm_names.map(&:first).join(', ')}"
  end

  def handle_creation_error(err)
    _log.error("PROXMOX: create_destination failed: #{err.message}")
    _log.error("PROXMOX: Backtrace: #{err.backtrace.join("\n")}")
    _log.error("PROXMOX: Setting provision state to error")
    update!(:state => "error")
    signal :abort_job, err.message
    raise
  end
end
