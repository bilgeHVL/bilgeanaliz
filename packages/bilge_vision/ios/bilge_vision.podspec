Pod::Spec.new do |s|
  s.name             = 'bilge_vision'
  s.version          = '0.1.0'
  s.summary          = 'Kamera kaydi ve Apple Vision iskelet cikarimi.'
  s.description      = 'AVFoundation ile yuksek kare hizli kayit, Vision ile vucut iskeleti.'
  s.homepage         = 'https://example.com'
  s.license          = { :type => 'MIT' }
  s.author           = { 'bilgeanaliz' => 'noreply@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
