Pod::Spec.new do |s|
  s.name             = 'live_card'
  s.version          = '0.1.0'
  s.summary          = 'The bus live card: a Live Activity on iOS.'
  s.homepage         = 'https://staseis.gr'
  s.license          = { :type => 'Proprietary' }
  s.author           = { 'Staseis' => 'staseis.gr' }
  s.source           = { :path => '.' }
  s.source_files     = 'live_card/Sources/live_card/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
end
