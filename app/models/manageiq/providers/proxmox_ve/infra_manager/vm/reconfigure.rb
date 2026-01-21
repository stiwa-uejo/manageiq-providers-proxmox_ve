module ManageIQ::Providers::ProxmoxVe::InfraManager::Vm::Reconfigure
  def reconfigurable?
    !template? && ext_management_system
  end

  def max_total_vcpus
    128
  end

  def max_cpu_cores_per_socket(_total_vcpus = nil)
    128
  end

  def max_vcpus
    max_total_vcpus
  end

  def max_memory_mb
    4.terabytes / 1.megabyte
  end

  def validate_config_spec(options)
    if power_state == "on"
      if options[:number_of_cpus]
        number_of_cpus = options[:number_of_cpus].to_i

        if number_of_cpus < cpu_total_cores
          raise MiqException::MiqVmError, _("Cannot remove CPUs from a running VM")
        end

        if number_of_cpus > cpu_total_cores && !cpu_hot_add_enabled
          raise MiqException::MiqVmError, _("CPU hotplug is not enabled for this VM")
        end
      end

      # Support both :vm_memory and :memory
      memory_value = options[:vm_memory] || options[:memory]
      if memory_value
        vm_memory = memory_value.to_i

        if vm_memory < ram_size
          raise MiqException::MiqVmError, _("Cannot remove memory from a running VM")
        end

        if vm_memory > ram_size && !memory_hot_add_enabled
          raise MiqException::MiqVmError, _("Memory hotplug requires both hotplug=memory and NUMA to be enabled")
        end
      end
    end
  end

  def build_config_spec(options)
    _log.info("build_config_spec called with options: #{options.inspect}")

    validate_config_spec(options)

    spec = {}
    spec[:cores] = options[:cores_per_socket].to_i if options[:cores_per_socket]
    spec[:sockets] = (options[:number_of_sockets] || (options[:number_of_cpus].to_i / (options[:cores_per_socket] || cpu_cores_per_socket || 1).to_i)) if options[:number_of_cpus]

    # Support both :vm_memory (from request) and :memory (from transformed spec)
    spec[:memory] = (options[:vm_memory] || options[:memory]).to_i if options[:vm_memory] || options[:memory]

    # NOTE: disk operations are handled separately, not in the spec
    if options[:disk_add] || options[:disk_remove] || options[:disk_resize]
      spec[:_disk_operations] = {
        :add    => options[:disk_add],
        :remove => options[:disk_remove],
        :resize => options[:disk_resize]
      }
    end

    _log.info("build_config_spec returning spec: #{spec.inspect}")

    spec
  end

  # This is what gets called by the base class
  def raw_reconfigure(spec)
    ext_management_system.vm_reconfigure(self, spec)
  end
end
