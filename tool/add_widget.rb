# Flutter'ın ürettiği Xcode projesine ana ekran widget'ı (WidgetKit eklentisi) hedefini ekler.
# Mac olmadan geliştirildiği için proje her derlemede üretilir; bu betik CI'da çalışır.
# Kullanım: ruby tool/add_widget.rb <paket kimliği> <sürüm> <derleme no> [imza: on|off]
require 'xcodeproj'
require 'fileutils'

bundle, version, build, signing = ARGV
abort 'kullanım: add_widget.rb <paket> <sürüm> <derleme> [on|off]' unless bundle && version && build
group = "group.#{bundle}"
src = File.expand_path('../ios_widget/PoyrazWidget', __dir__)
dst = 'ios/PoyrazWidget'

FileUtils.rm_rf(dst)
FileUtils.cp_r(src, dst)
File.write("#{dst}/PoyrazWidget.entitlements", <<~PL)
  <?xml version="1.0" encoding="UTF-8"?>
  <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
  <plist version="1.0"><dict>
    <key>com.apple.security.application-groups</key><array><string>#{group}</string></array>
  </dict></plist>
PL

proj = Xcodeproj::Project.open('ios/Runner.xcodeproj')
abort 'PoyrazWidget zaten ekli' if proj.targets.any? { |t| t.name == 'PoyrazWidget' }
app = proj.targets.find { |t| t.name == 'Runner' } or abort 'Runner hedefi yok'

ext = proj.new_target(:app_extension, 'PoyrazWidget', :ios, '15.0', nil, :swift)
grp = proj.main_group.new_group('PoyrazWidget', 'PoyrazWidget')
swift = grp.new_reference('PoyrazWidget.swift')
grp.new_reference('Info.plist')
grp.new_reference('PoyrazWidget.entitlements')
ext.add_file_references([swift])
ext.add_system_frameworks(%w[WidgetKit SwiftUI])

ext.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_NAME'] = 'PoyrazWidget'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = "#{bundle}.widget"
  s['INFOPLIST_FILE'] = 'PoyrazWidget/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['PP_APP_GROUP'] = group
  s['MARKETING_VERSION'] = version
  s['CURRENT_PROJECT_VERSION'] = build
  s['SWIFT_VERSION'] = '5.0'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SKIP_INSTALL'] = 'YES'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = ''
  if signing == 'on'
    s['CODE_SIGN_ENTITLEMENTS'] = 'PoyrazWidget/PoyrazWidget.entitlements'
    s['CODE_SIGN_STYLE'] = 'Automatic'
  else
    s['CODE_SIGNING_ALLOWED'] = 'NO'
  end
end

# uygulamaya göm (Flutter'ın "Thin Binary" betiğinden önce; yoksa döngü hatası olur)
app.add_dependency(ext)
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
bf = embed.add_file_reference(ext.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
phases = app.build_phases
phases.delete(embed)
thin = phases.index { |p| p.respond_to?(:name) && p.name.to_s =~ /Thin Binary/ } || phases.length
phases.insert(thin, embed)

# ---------- bildirimde afiş: Notification Service Extension ----------
nsrc = File.expand_path('../ios_widget/PoyrazNotify', __dir__)
ndst = 'ios/PoyrazNotify'
FileUtils.rm_rf(ndst)
FileUtils.cp_r(nsrc, ndst)
nse = proj.new_target(:app_extension, 'PoyrazNotify', :ios, '15.0', nil, :swift)
ngrp = proj.main_group.new_group('PoyrazNotify', 'PoyrazNotify')
nswift = ngrp.new_reference('NotificationService.swift')
ngrp.new_reference('Info.plist')
nse.add_file_references([nswift])
nse.add_system_frameworks(%w[UserNotifications])
nse.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_NAME'] = 'PoyrazNotify'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = "#{bundle}.notify"
  s['INFOPLIST_FILE'] = 'PoyrazNotify/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['MARKETING_VERSION'] = version
  s['CURRENT_PROJECT_VERSION'] = build
  s['SWIFT_VERSION'] = '5.0'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SKIP_INSTALL'] = 'YES'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  if signing == 'on'
    s['CODE_SIGN_STYLE'] = 'Automatic'
  else
    s['CODE_SIGNING_ALLOWED'] = 'NO'
  end
end
app.add_dependency(nse)
nbf = embed.add_file_reference(nse.product_reference, true)
nbf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

proj.save
puts "PoyrazNotify eklendi: #{bundle}.notify"
puts "PoyrazWidget eklendi: #{bundle}.widget · #{group} · #{version} (#{build}) · imza #{signing || 'off'}"
puts app.build_phases.map { |p| p.display_name }.join(' → ')
