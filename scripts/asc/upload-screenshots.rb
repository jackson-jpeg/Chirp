#!/usr/bin/env ruby
# Uploads App Store screenshots to version 2.0.0's en-US iPhone 6.9" set
# (APP_IPHONE_67 in the API, 1320 x 2868), in file-name order, then reads the
# set back. App Store Connect's three steps per image: reserve, PUT the bytes
# to each upload operation, commit with the MD5.
#
# An App Store Connect write: only with Jackson's own yes for this exact upload
# (the 7 he approved in Inbox 465ab195; the upload itself asked in b482c68e).
#
# RUN ON THE MAC (asc-api.rb needs the .p8 in ~/.sanger-build):
#   ruby scripts/asc/upload-screenshots.rb <dir of PNGs>            # dry run
#   ruby scripts/asc/upload-screenshots.rb <dir of PNGs> --apply
#
# Refuses if the set already holds screenshots, unless --replace (removes them
# first; Jackson's yes for that too: Inbox 766a1ee5). Submits nothing.
require 'json'; require 'net/http'; require 'uri'; require 'digest'; require 'open3'

APP_ID       = '6761436901'
VERSION      = '2.0.0'
LOCALE       = 'en-US'
DISPLAY_TYPE = 'APP_IPHONE_67'
ASC          = File.join(__dir__, 'asc-api.rb')

dir = ARGV[0]
abort 'usage: upload-screenshots.rb <dir of PNGs> [--apply] [--replace]' unless dir && File.directory?(dir)
apply = ARGV.include?('--apply')
replace = ARGV.include?('--replace')
existing = []
pngs = Dir.glob(File.join(dir, '*.png')).sort
abort "no PNGs in #{dir}" if pngs.empty?
abort "#{pngs.length} PNGs: App Store takes at most 10 per set" if pngs.length > 10

def call(*args, body: nil)
  out, status = Open3.capture2('ruby', ASC, *args, stdin_data: body.to_s)
  abort "asc-api failed: #{out}" unless status.success?
  code = out[/\AHTTP (\d+)/, 1].to_i
  json = out.sub(/\AHTTP \d+\n?/, '')
  [code, json.strip.empty? ? {} : JSON.parse(json)]
end

code, versions = call('GET', "/v1/apps/#{APP_ID}/appStoreVersions?filter%5BversionString%5D=#{VERSION}")
abort "version lookup failed (HTTP #{code})" unless code == 200
version = versions['data'].first or abort "no version #{VERSION}"
puts "version #{VERSION} #{version['id']} state=#{version['attributes']['appStoreState']}"

code, locs = call('GET', "/v1/appStoreVersions/#{version['id']}/appStoreVersionLocalizations")
abort "localizations lookup failed (HTTP #{code})" unless code == 200
loc = locs['data'].find { |l| l['attributes']['locale'] == LOCALE } or abort "no #{LOCALE} localization"
puts "localization #{LOCALE} #{loc['id']}"

def find_set(loc_id)
  code, sets = call('GET', "/v1/appStoreVersionLocalizations/#{loc_id}/appScreenshotSets")
  abort "screenshot sets lookup failed (HTTP #{code})" unless code == 200
  sets['data'].find { |s| s['attributes']['screenshotDisplayType'] == DISPLAY_TYPE }
end

def shots_in(set_id)
  code, shots = call('GET', "/v1/appScreenshotSets/#{set_id}/appScreenshots")
  abort "screenshots lookup failed (HTTP #{code})" unless code == 200
  shots['data']
end

set = find_set(loc['id'])
if set
  existing = shots_in(set['id'])
  puts "set #{DISPLAY_TYPE} #{set['id']}: #{existing.length} screenshot(s)"
  existing.each do |s|
    puts "  now: #{s['attributes']['fileName']} #{s['id']}"
  end
  unless existing.empty? || replace
    abort "refused: the set already holds #{existing.length} screenshot(s); nothing changed (--replace removes them, with Jackson's yes)"
  end
else
  puts "set #{DISPLAY_TYPE}: none yet"
end

pngs.each do |p|
  b = File.binread(p)
  w, h = b[16, 8].unpack('NN')
  puts "  #{File.basename(p)} #{w}x#{h} #{b.bytesize} bytes md5 #{Digest::MD5.hexdigest(b)}"
  abort "#{File.basename(p)} is #{w}x#{h}, not 1320x2868" unless [w, h] == [1320, 2868]
end

unless apply
  puts "dry run: would remove #{existing.length} and upload #{pngs.length} screenshot(s) in this order; add --apply"
  exit 0
end

existing.each do |s|
  code, res = call('DELETE', "/v1/appScreenshots/#{s['id']}")
  abort "removing #{s['attributes']['fileName']} failed (HTTP #{code}): #{res}" unless code == 204
  puts "removed #{s['attributes']['fileName']}"
end

unless set
  body = { data: { type: 'appScreenshotSets', attributes: { screenshotDisplayType: DISPLAY_TYPE },
                   relationships: { appStoreVersionLocalization: { data: { type: 'appStoreVersionLocalizations', id: loc['id'] } } } } }
  code, res = call('POST', '/v1/appScreenshotSets', '-', body: body.to_json)
  abort "set create failed (HTTP #{code}): #{res}" unless code == 201
  set = res['data']
  puts "created set #{set['id']}"
end

pngs.each do |p|
  bytes = File.binread(p)
  name = File.basename(p)
  reserve = { data: { type: 'appScreenshots', attributes: { fileName: name, fileSize: bytes.bytesize },
                      relationships: { appScreenshotSet: { data: { type: 'appScreenshotSets', id: set['id'] } } } } }
  code, res = call('POST', '/v1/appScreenshots', '-', body: reserve.to_json)
  abort "reserve #{name} failed (HTTP #{code}): #{res}" unless code == 201
  shot = res['data']['id']
  res['data']['attributes']['uploadOperations'].each do |op|
    uri = URI(op['url'])
    req = Net::HTTP.const_get(op['method'].capitalize).new(uri)
    op['requestHeaders'].each { |h| req[h['name']] = h['value'] }
    req.body = bytes.byteslice(op['offset'], op['length'])
    r = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |h| h.request(req) }
    abort "#{name}: upload part at #{op['offset']} failed: HTTP #{r.code}" unless r.code.to_i.between?(200, 299)
  end
  commit = { data: { type: 'appScreenshots', id: shot,
                     attributes: { uploaded: true, sourceFileChecksum: Digest::MD5.hexdigest(bytes) } } }
  code, res = call('PATCH', "/v1/appScreenshots/#{shot}", '-', body: commit.to_json)
  abort "commit #{name} failed (HTTP #{code}): #{res}" unless code == 200
  puts "uploaded #{name}: #{shot}"
end

# Read back (processing can take a minute; COMPLETE is the goal).
sleep 20
shots = shots_in(set['id'])
puts "read-back: set #{set['id']} holds #{shots.length} screenshot(s)"
shots.each do |s|
  a = s['attributes']
  puts "  #{a['fileName']} #{a.dig('assetDeliveryState', 'state')} #{a.dig('imageAsset', 'width')}x#{a.dig('imageAsset', 'height')}"
end
