Pod::Spec.new do |s|
  s.name             = 'poyraz_push'
  s.version          = '1.0.0'
  s.summary          = 'APNs bridge for Poyraz Player'
  s.description      = 'Registers for Apple push notifications and forwards the device token and taps to Flutter.'
  s.homepage         = 'https://github.com/poyrazsenn/poyrazplayer'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Poyraz' => 'noreply@github.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
