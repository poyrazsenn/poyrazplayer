Pod::Spec.new do |s|
  s.name             = 'poyraz_airplay'
  s.version          = '1.0.0'
  s.summary          = 'AirPlay bridge for Poyraz Player'
  s.description      = 'Plays a server stream with AVPlayer while an AirPlay route is active.'
  s.homepage         = 'https://github.com/poyrazsenn/poyrazplayer'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Poyraz' => 'noreply@github.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.frameworks       = 'AVFoundation', 'AVKit'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
