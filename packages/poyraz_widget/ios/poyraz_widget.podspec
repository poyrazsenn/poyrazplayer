Pod::Spec.new do |s|
  s.name             = 'poyraz_widget'
  s.version          = '1.0.0'
  s.summary          = 'Home screen widget bridge for Poyraz Player'
  s.description      = 'Shares data with the WidgetKit extension through an App Group and reloads widget timelines.'
  s.homepage         = 'https://github.com/poyrazsenn/poyrazplayer'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Poyraz' => 'noreply@github.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
  s.weak_frameworks  = 'WidgetKit'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
