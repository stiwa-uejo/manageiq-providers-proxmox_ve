class ManageIQ::Providers::ProxmoxVe::InfraManager::ProvisionWorkflow < ManageIQ::Providers::InfraManager::ProvisionWorkflow
  def initialize(values, requester, options = {})
    _log.info("Proxmox ProvisionWorkflow initialize called")

    values ||= {}
    values[:number_of_vms] ||= 1
    values[:vm_name] ||= ""
    values[:vm_description] ||= ""

    # Hardware defaults
    values[:number_of_sockets] ||= 1
    values[:cores_per_socket] ||= 1
    values[:vm_memory] ||= 1024
    values[:cpu_limit] ||= -1
    values[:memory_limit] ||= -1
    values[:cpu_reserve] ||= 0

    super
  end

  def refresh_field_values(options = {})
    _log.info("Proxmox: refresh_field_values called")

    @values[:number_of_sockets] ||= 1
    @values[:cores_per_socket] ||= 1
    @values[:vm_memory] ||= 1024
    @values[:cpu_limit] ||= -1
    @values[:memory_limit] ||= -1
    @values[:cpu_reserve] ||= 0

    super if defined?(super)

    @options ||= {}

    safe_options = {}

    # ONLY fields actually in your dialog
    defined_fields = [
      :disk_format, :cpu_limit, :memory_limit, :number_of_sockets,
      :cores_per_socket, :cpu_reserve, :vm_memory, :memory_reserve,
      :allocated_disk_storage, :network_adapters, :cpu_hot_add,
      :cpu_hot_remove, :memory_hot_add, :vm_name, :number_of_vms, :vm_description
    ]

    defined_fields.each do |field|
      safe_options[field] = (@options[field].presence || case field
                                                         when :number_of_sockets, :cores_per_socket, :network_adapters
                                                           [1, "1"]
                                                         when :vm_memory
                                                           [1024, "1024"]
                                                         when :cpu_limit, :memory_limit
                                                           [-1, "-1"]
                                                         when :cpu_reserve
                                                           [0, "0"]
                                                         when :disk_format
                                                           ["unchanged", "Default"]
                                                         else
                                                           [nil, ""]
                                                         end)
    end

    @options = safe_options
    _log.info("Proxmox: refresh_field_values completed with #{@options.keys.count} fields")
  end

  def self.default_dialog_file
    'miq_provision_proxmox_dialogs_template'
  end

  def self.provider_model
    ManageIQ::Providers::ProxmoxVe::InfraManager
  end

  def self.provision_class(_via = nil)
    ManageIQ::Providers::ProxmoxVe::InfraManager::Provision
  end

  def request_task_class
    ManageIQ::Providers::ProxmoxVe::InfraManager::Provision
  end

  def supports_pxe?
    false
  end

  def supports_iso?
    false
  end

  def supports_cloud_init?
    false
  end

  # Dialog field methods

  def allowed_provision_types(_options = {})
    {
      "proxmox" => "Proxmox VM"
    }
  end

  def allowed_vm_filters(_options = {})
    {
      "all"            => "All Templates",
      "deprecated"     => "Show Deprecated",
      "non_deprecated" => "Hide Deprecated"
    }
  end

  def allowed_linked_clone(_options = {})
    {
      false => "No",
      true  => "Yes"
    }
  end

  def allowed_snapshot(_options = {})
    {
      "" => "None"
    }
  end

  def allowed_vm_prefix(_options = {})
    {
      "" => ""
    }
  end

  def allowed_vm_auto_start(_options = {})
    {
      false => "No",
      true  => "Yes"
    }
  end

  def allowed_number_of_vms(_options = {})
    @allowed_number_of_vms ||= (1..10).index_with { |i| i.to_s }
  end

  def allowed_number_of_cpus(_options = {})
    (1..128).to_a
  end

  def allowed_disk_format(_options = {})
    {
      "thick"     => "Thick",
      "thin"      => "Thin",
      "unchanged" => "Default"
    }
  end

  def allowed_network_adapters(_options = {})
    @allowed_network_adapters ||= (1..4).index_with { |i| i.to_s }
  end

  def allowed_instance_type(_options = {})
    {}
  end

  def allowed_sys_type(_options = {})
    {}
  end

  def allowed_cloud_volumes(_options = {})
    {}
  end

  def allowed_storage_type(_options = {})
    {}
  end

  def allowed_boot_disk_size(_options = {})
    {}
  end

  def allowed_is_preemptible(_options = {})
    {false => "No", true => "Yes"}
  end

  def allowed_cpu_hot_add(_options = {})
    {false => "No", true => "Yes"}
  end

  def allowed_cpu_hot_remove(_options = {})
    {false => "No", true => "Yes"}
  end

  def allowed_memory_hot_add(_options = {})
    {false => "No", true => "Yes"}
  end

  def allowed_ssh_public_key(_options = {})
    {}
  end

  def allowed_disk_sparsity(_options = {})
    {false => "No", true => "Yes"}
  end

  def allowed_guest_access_key_pair(_options = {})
    {}
  end

  def allowed_monitoring(_options = {})
    {}
  end

  def allowed_allocated_disk_storage(_options = {})
    {}
  end

  def allowed_templates(_options = {})
    @allowed_templates ||= fetch_templates
  end

  def allowed_schedule_type(_options = {})
    {
      "schedule"    => "Schedule",
      "immediately" => "Immediately on Approval"
    }
  end

  def default_schedule_time(_options = {})
    # Return times for scheduling
    {
      1.hour.from_now.to_i => "1 hour from now",
      1.day.from_now.to_i  => "1 day from now",
      1.week.from_now.to_i => "1 week from now"
    }
  end

  def allowed_hosts(_options = {})
    @allowed_hosts ||= fetch_hosts
  end

  def allowed_hosts_obj(_options = {})
    # Proxmox doesn't use hosts concept like VMware
    @allowed_hosts_obj ||= []
  end

  def allowed_storages(_options = {})
    @allowed_storages ||= fetch_storages
  end

  def dialog_name_from_automate(message = 'get_dialog_name')
    # Call parent with both required arguments
    super(message, {'platform' => 'proxmox'})
  rescue => err
    _log.warn("dialog_name_from_automate failed: #{err.message}, falling back to default_dialog_file")
    # Fall back to the default dialog
    self.class.default_dialog_file
  end

  def allowed_networks(_options = {})
    @allowed_networks ||= fetch_networks
  end

  def allowed_folders(_options = {})
    @allowed_folders ||= {}
  end

  def allowed_resource_pools(_options = {})
    @allowed_resource_pools ||= {}
  end

  def allowed_storage_profiles(_options = {})
    @allowed_storage_profiles ||= {}
  end

  def allowed_clusters(_options = {})
    @allowed_clusters ||= {}
  end

  def allowed_datastores(_options = {})
    @allowed_datastores ||= {}
  end

  def get_timezones(_options = {})
    @get_timezones ||= {
      ""                    => "--- Select timezone ---",
      "UTC"                 => "(GMT+00:00) UTC",
      "Europe/London"       => "(GMT+00:00) London",
      "Europe/Berlin"       => "(GMT+01:00) Berlin",
      "Europe/Vienna"       => "(GMT+01:00) Vienna",
      "Europe/Paris"        => "(GMT+01:00) Paris",
      "America/New_York"    => "(GMT-05:00) New York",
      "America/Chicago"     => "(GMT-06:00) Chicago",
      "America/Los_Angeles" => "(GMT-08:00) Los Angeles",
      "Asia/Tokyo"          => "(GMT+09:00) Tokyo",
      "Australia/Sydney"    => "(GMT+10:00) Sydney"
    }
  end

  # Validation methods

  def validate_vm_name(_field = nil, _values = nil, _dlg = nil, _fld = nil, _value = nil)
    vm_name = get_value(:vm_name)
    return "'VM Name' is required" if vm_name.blank?
    return "Name has already been taken" if name_taken?(vm_name)

    nil
  end

  def validate_field(field, values)
    case field.to_sym
    when :vm_name
      validate_vm_name
    else
      super if defined?(super)
    end
  end

  def validate(values)
    values ||= {}
    values[:number_of_vms] ||= 1
    values[:vm_name] ||= ""
    values[:vm_description] ||= ""

    super if defined?(super)
  end

  # Request methods

  def make_request(req_id, values, requester = nil, auto_approve = false)
    values[:number_of_vms] = 1 if values[:number_of_vms].blank?
    super
  end

  def set_default_values
    super
    @values[:number_of_vms] = 1 if @values[:number_of_vms].blank?
  end

  def init_from_dialog(init_values)
    super
    @values[:number_of_vms] = 1 if @values[:number_of_vms].blank?
  end

  # Field handling

  def get_field(field, dialog_name, *args)
    result = fetch_field_from_super(field, dialog_name, *args)
    return result if result

    case field.to_sym
    when :vm_filter
      {:values => allowed_vm_filters, :data_type => :string, :required => false}
    when :src_vm_id
      {:values => allowed_templates, :data_type => :integer, :required => true}
    when :provision_type
      {:values => allowed_provision_types, :data_type => :string, :required => true}
    when :linked_clone
      {:values => allowed_linked_clone, :data_type => :boolean, :required => false}
    when :snapshot
      {:values => allowed_snapshot, :data_type => :string, :required => false}
    when :vm_prefix
      {:values => allowed_vm_prefix, :data_type => :string, :required => false}
    when :vm_auto_start
      {
        :values      => allowed_vm_auto_start,
        :data_type   => :boolean,
        :required    => false,
        :default     => false,
        :description => "Start VM after creation",
        :display     => :edit
      }
    else
      method_name = "allowed_#{field}s"
      if respond_to?(method_name)
        values = send(method_name)
        values = {} if values.nil?
        {:values => values, :data_type => :string, :required => false}
      else
        {:values => {}, :data_type => :string, :required => false}
      end
    end
  end

  def get_value(field)
    return field unless field.respond_to?(:to_sym)

    value = values[field.to_sym] || values[field.to_s]
    log_nil_value_warning(field) if value.nil?
    value
  end

  def get_option(field)
    get_value(field)
  end

  private

  def fetch_templates
    return {} unless @ems

    templates = @ems.miq_templates
    _log.info("Found #{templates.count} templates")
    templates.each_with_object({}) { |t, hash| hash[t.id] = t.name }
  rescue => err
    _log.error("allowed_templates failed: #{err.message}")
    {}
  end

  def fetch_hosts
    return {} unless @ems

    all_hosts = @ems.hosts.available rescue @ems.hosts
    all_hosts.each_with_object({}) { |h, hash| hash[h.id] = h.name }
  end

  def fetch_storages
    return {} unless @ems

    storages = fetch_storage_list
    storages.empty? ? {"local" => "local"} : storages.each_with_object({}) { |s, hash| hash[s.id] = s.name }
  rescue => err
    _log.error("allowed_storages failed: #{err.message}")
    {"local" => "local"}
  end

  def fetch_storage_list
    return [] unless @ems.respond_to?(:connect) && @ems.connect.respond_to?(:storages)

    @ems.connect.cluster.resources(type: 'storage') rescue []
  end

  def fetch_networks
    return {} unless @ems

    networks = @ems.cloud_networks rescue []
    networks.empty? ? {} : networks.each_with_object({}) { |n, hash| hash[n.ems_ref] = n.name }
  end

  def name_taken?(vm_name)
    @ems && @ems.vms_and_templates.where(:name => vm_name).exists?
  end

  def fetch_field_from_super(field, dialog_name, *args)
    result = super(field, dialog_name, *args)

    if result && [:string, :integer].include?(result[:data_type]) &&
       result[:display] == :edit && result[:values].nil?
      return result
    end

    result[:values] = {} if result && result[:values].nil?
    return result if result && result[:values]
  rescue => err
    _log.info("get_field super failed for #{field}: #{err.message}")
    nil
  end

  def log_nil_value_warning(field)
    critical_fields = [:number_of_sockets, :cores_per_socket, :vm_memory, :cpu_limit, :memory_limit, :cpu_reserve]
    return unless critical_fields.include?(field.to_sym)

    _log.warn("Proxmox: get_value returning nil for field: #{field}")
  end
end
