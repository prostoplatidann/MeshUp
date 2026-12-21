Pod::Spec.new do |s|
  s.name = 'meshup_ios_session'
  s.version = '0.1.0'
  s.summary = 'Local iOS session adapter for MeshUp.'
  s.description = 'A private Flutter plugin wrapping Apple Keychain Services.'
  s.homepage = 'https://github.com/prostoplatidann/MeshUp'
  s.license = { :type => 'Private' }
  s.author = 'MeshUp'
  s.source = { :path => '.' }
  s.source_files = 'meshup_ios_session/Sources/meshup_ios_session/**/*.swift'
  s.dependency 'Flutter'
  s.frameworks = 'Security'
  s.platform = :ios, '15.0'
  s.swift_version = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
