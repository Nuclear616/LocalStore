#!/usr/bin/env ruby
# Adds the StikJIT helper extension and embeds the official XCFramework.
# Run after Vendor/StikJIT.xcframework has been downloaded and verified.
require "xcodeproj"

project_path = "AltStore.xcodeproj"
project = Xcodeproj::Project.open(project_path)
host = project.targets.find { |target| target.name == "LocalStore" }
abort "LocalStore host target was not found" unless host

helper = project.targets.find { |target| target.name == "StikJITHelper" }
unless helper
  helper = project.new_target(:app_extension, "StikJITHelper", :ios, "17.4")
end

helper_group = project.main_group.groups.find { |group| group.display_name == "StikJITHelper" }
helper_group ||= project.main_group.new_group("StikJITHelper", "StikJITHelper")
handler_ref = helper_group.files.find { |file| file.path == "StikJITHelperHandler.swift" }
handler_ref ||= helper_group.new_file("StikJITHelperHandler.swift")
info_ref = helper_group.files.find { |file| file.path == "Info.plist" }
info_ref ||= helper_group.new_file("Info.plist")
script_ref = helper_group.files.find { |file| file.path == "Geode.js" }
script_ref ||= helper_group.new_file("Geode.js")

shared_ref = project.main_group.files.find { |file| file.path == "SideStore/Core/JIT/StikJITHelperRequest.swift" }
shared_ref ||= project.main_group.new_file("SideStore/Core/JIT/StikJITHelperRequest.swift")

framework_ref = project.main_group.files.find { |file| file.path == "Vendor/StikJIT.xcframework" }
framework_ref ||= project.main_group.new_file("Vendor/StikJIT.xcframework")
framework_ref.last_known_file_type = "wrapper.xcframework"

[handler_ref, shared_ref].each do |file_ref|
  helper.source_build_phase.add_file_reference(file_ref) unless
    helper.source_build_phase.files_references.include?(file_ref)
end

helper.resources_build_phase.add_file_reference(script_ref) unless helper.resources_build_phase.files_references.include?(script_ref)

helper.frameworks_build_phase.add_file_reference(framework_ref) unless
  helper.frameworks_build_phase.files_references.include?(framework_ref)

helper_embed = helper.copy_files_build_phases.find { |phase| phase.dst_subfolder_spec.to_s == "10" }
helper_embed ||= helper.new_copy_files_build_phase("Embed Frameworks")
helper_embed.dst_subfolder_spec = "10"
unless helper_embed.files_references.include?(framework_ref)
  build_file = helper_embed.add_file_reference(framework_ref, true)
  build_file.settings = { "ATTRIBUTES" => ["CodeSignOnCopy", "RemoveHeadersOnCopy"] }
end

host_embed = host.copy_files_build_phases.find { |phase| phase.name == "Embed Foundation Extensions" }
host_embed ||= host.new_copy_files_build_phase("Embed Foundation Extensions")
host_embed.dst_subfolder_spec = "13"
unless host_embed.files_references.include?(helper.product_reference)
  build_file = host_embed.add_file_reference(helper.product_reference, true)
  build_file.settings = { "ATTRIBUTES" => ["RemoveHeadersOnCopy"] }
end
host.add_dependency(helper) unless host.dependencies.any? { |dependency| dependency.target == helper }

helper.build_configurations.each do |configuration|
  settings = configuration.build_settings
  settings["APPLICATION_EXTENSION_API_ONLY"] = "YES"
  settings["CODE_SIGNING_ALLOWED"] = "NO"
  settings["CODE_SIGNING_REQUIRED"] = "NO"
  settings["CODE_SIGN_ENTITLEMENTS"] = ""
  settings["GENERATE_INFOPLIST_FILE"] = "NO"
  settings["INFOPLIST_FILE"] = "StikJITHelper/Info.plist"
  settings["IPHONEOS_DEPLOYMENT_TARGET"] = "17.4"
  settings["LD_RUNPATH_SEARCH_PATHS"] = ["$(inherited)", "@executable_path/Frameworks"]
  settings["PRODUCT_BUNDLE_IDENTIFIER"] = "$(MAIN_BUNDLE_IDENTIFIER).StikJITHelper"
  settings["PRODUCT_NAME"] = "$(TARGET_NAME)"
  settings["SKIP_INSTALL"] = "YES"
  settings["SUPPORTED_PLATFORMS"] = "iphoneos"
  settings["SWIFT_VERSION"] = "5.0"
  settings["TARGETED_DEVICE_FAMILY"] = "1,2"
end

project.save
puts "StikJIT helper target integrated and embedded in LocalStore."
