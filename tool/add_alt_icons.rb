# Destekçi paketi: ios_icons/*.png → Runner'a alternatif uygulama simgeleri (AppIcon-<Ad>).
# Xcode 13+ asset kataloğundaki ek simge setlerini derleme ayarıyla uygulamaya katar.
# Kullanım (flutter create'ten sonra, CI'da): ruby tool/add_alt_icons.rb
require 'xcodeproj'
require 'fileutils'
require 'json'

names = Dir['ios_icons/*.png'].map { |f| File.basename(f, '.png') }.sort
abort 'ios_icons boş' if names.empty?
cat = 'ios/Runner/Assets.xcassets'
names.each do |n|
  dir = "#{cat}/AppIcon-#{n}.appiconset"
  FileUtils.rm_rf(dir)
  FileUtils.mkdir_p(dir)
  FileUtils.cp("ios_icons/#{n}.png", "#{dir}/icon.png")
  File.write("#{dir}/Contents.json", JSON.pretty_generate({
    'images' => [{ 'filename' => 'icon.png', 'idiom' => 'universal', 'platform' => 'ios', 'size' => '1024x1024' }],
    'info' => { 'author' => 'xcode', 'version' => 1 },
  }))
end

proj = Xcodeproj::Project.open('ios/Runner.xcodeproj')
app = proj.targets.find { |t| t.name == 'Runner' } or abort 'Runner hedefi yok'
app.build_configurations.each do |c|
  c.build_settings['ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES'] = names.map { |n| "AppIcon-#{n}" }.join(' ')
  c.build_settings['ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS'] = 'NO'
end
proj.save
puts "alternatif simgeler: #{names.join(', ')}"
