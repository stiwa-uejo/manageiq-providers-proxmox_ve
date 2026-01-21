module ManageIQ
  module Providers
    module ProxmoxVe
      class Engine < ::Rails::Engine
        isolate_namespace ManageIQ::Providers::ProxmoxVe

        config.autoload_paths << root.join('app', 'models').to_s
        config.autoload_paths << root.join('lib').to_s

        # Force load EventCatcher classes early for worker discovery
        # initializer 'manageiq.providers.proxmox_ve.load_event_catcher', :before => :finisher_hook do
        #   begin
        #     # Require the files explicitly - correct relative paths from engine.rb location
        #     require_relative '../../../../app/models/manageiq/providers/proxmox_ve/infra_manager/event_catcher'
        #     require_relative '../../../../app/models/manageiq/providers/proxmox_ve/infra_manager/runner'
        #     require_relative '../../../../app/models/manageiq/providers/proxmox_ve/infra_manager/stream'

        #     # Touch the class to ensure it's loaded into memory
        #     ::ManageIQ::Providers::ProxmoxVe::InfraManager::EventCatcher

        #     Rails.logger.info("✅ ProxmoxVe EventCatcher classes loaded for worker discovery")
        #   rescue => e
        #     Rails.logger.warn("⚠️  Failed to preload ProxmoxVe EventCatcher: #{e.message}")
        #   end
        # end

        initializer :append_secrets do |app|
          app.config.paths["config/secrets"] << root.join("config", "secrets.defaults.yml").to_s
          app.config.paths["config/secrets"] << root.join("config", "secrets.yml").to_s
        end

        # Register VmOrTemplate vendor type
        initializer "manageiq.providers.proxmox_ve.vendor_registration", :after => :finisher_hook do
          Rails.logger.info "=== PROXMOX VE VENDOR REGISTRATION INITIALIZER RUNNING ==="

          if defined?(::VmOrTemplate::VENDOR_TYPES)
            Rails.logger.info "VmOrTemplate::VENDOR_TYPES defined, current keys: #{::VmOrTemplate::VENDOR_TYPES.keys}"

            if !::VmOrTemplate::VENDOR_TYPES.key?("proxmox")
              ::VmOrTemplate::VENDOR_TYPES["proxmox"] = "Proxmox VE"
              Rails.logger.info "✅ Added 'proxmox' to VmOrTemplate vendor types"
              puts "✅ Added 'proxmox' to VmOrTemplate vendor types"
            else
              Rails.logger.info "ℹ️  'proxmox' already exists in VmOrTemplate vendor types"
              puts "ℹ️  'proxmox' already exists in VmOrTemplate vendor types"
            end
          else
            Rails.logger.warn "❌ VmOrTemplate::VENDOR_TYPES not defined yet"
            puts "❌ VmOrTemplate::VENDOR_TYPES not defined"
          end
        end

        def self.vmdb_plugin?
          true
        end

        def self.plugin_name
          _('Proxmox VE Provider')
        end

        def self.init_loggers
          $proxmox_ve_log ||= Vmdb::Loggers.create_logger("proxmox_ve.log")
        end

        def self.apply_logger_config(config)
          Vmdb::Loggers.apply_config_value(config, $proxmox_ve_log, :level_proxmox_ve)
        end
      end
    end
  end
end
