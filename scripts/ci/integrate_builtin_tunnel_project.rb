#!/usr/bin/env ruby
# Adds the embedded LocalStore Packet Tunnel Provider and its app embedding.
require "xcodeproj"

project = Xcodeproj::Project.open("AltStore.xcodeproj")
host = project.targets.find { |target| target.name == "LocalStore" }
abort "LocalStore host target was not found" unless host

provider = project.targets.find { |target| target.name == "BuiltInTunnelExtension" }
provider ||= project.new_target(:app_extension, "BuiltInTunnelExtension", :ios, "17.4")

group = project.main_group.groups.find { |item| item.display_name == "BuiltInTunnelExtension" }
group ||= project.main_group.new_group("BuiltInTunnelExtension", "BuiltInTunnelExtension")
provider_source = group.files.find { |file| file.path == "BuiltInTunnelProvider.swift" }
provider_source ||= group.new_file("BuiltInTunnelProvider.swift")
provider_info = group.files.find { |file| file.path == "Info.plist" }
provider_info ||= group.new_file("Info.plist")
provider_entitlements = group.files.find { |file| file.path == "BuiltInTunnelExtension.entitlements" }
provider_entitlements ||= group.new_file("BuiltInTunnelExtension.entitlements")

provider.source_build_phase.add_file_reference(provider_source) unless
  provider.source_build_phase.files_references.include?(provider_source)

host_group = project.main_group.groups.find { |item| item.display_name == "SideStore" }
abort "SideStore source group was not found" unless host_group
advanced_group = host_group.groups.find { |item| item.display_name == "Views" }
abort "SideStore Views group was not found" unless advanced_group
# The host source tree is synchronized, so BuiltInTunnelManager.swift is compiled automatically.

embed = host.copy_files_build_phases.find { |phase| phase.name == "Embed Foundation Extensions" }
embed ||= host.new_copy_files_build_phase("Embed Foundation Extensions")
embed.dst_subfolder_spec = "13"
unless embed.files_references.include?(provider.product_reference)
  build_file = embed.add_file_reference(provider.product_reference, true)
  build_file.settings = { "ATTRIBUTES" => ["RemoveHeadersOnCopy"] }
end
host.add_dependency(provider) unless host.dependencies.any? { |dependency| dependency.target == provider }

provider.build_configurations.each do |configuration|
  settings = configuration.build_settings
  settings["APPLICATION_EXTENSION_API_ONLY"] = "YES"
  settings["CODE_SIGNING_ALLOWED"] = "NO"
  settings["CODE_SIGNING_REQUIRED"] = "NO"
  settings["CODE_SIGN_ENTITLEMENTS"] = "BuiltInTunnelExtension/BuiltInTunnelExtension.entitlements"
  settings["GENERATE_INFOPLIST_FILE"] = "NO"
  settings["INFOPLIST_FILE"] = "BuiltInTunnelExtension/Info.plist"
  settings["IPHONEOS_DEPLOYMENT_TARGET"] = "17.4"
  settings["PRODUCT_BUNDLE_IDENTIFIER"] = "$(MAIN_BUNDLE_IDENTIFIER).BuiltInTunnelProvider"
  settings["PRODUCT_NAME"] = "$(TARGET_NAME)"
  settings["SKIP_INSTALL"] = "YES"
  settings["SUPPORTED_PLATFORMS"] = "iphoneos"
  settings["SWIFT_VERSION"] = "5.0"
  settings["TARGETED_DEVICE_FAMILY"] = "1,2"
end

project.save
puts "Built-In Packet Tunnel extension target integrated and embedded."
