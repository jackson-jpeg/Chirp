#!/usr/bin/env ruby
# Two writes Jackson approved (Inbox 90ace811, 2026-12-07; the lead relayed his
# "yes" to doing them with this repo script, 17:42 UTC):
#   1. Big Birdhouse (IAP 6836146019) available in every territory, and in new ones.
#   2. Version 2.0.0's copyright: "2026 Unpossible Studio LLC".
# Then RE-READS both.
#
# RUN ON THE MAC (asc-api.rb needs the .p8 in ~/.sanger-build):
#   ruby scripts/asc/set-iap-availability-copyright.rb           # dry run
#   ruby scripts/asc/set-iap-availability-copyright.rb --apply
#
# Nothing here submits, and the purchase is not attached to a version.

require 'json'
require 'open3'

APP_ID    = '6761436901'
IAP_ID    = '6836146019'
VERSION   = '2.0.0'
COPYRIGHT = '2026 Unpossible Studio LLC'
ASC       = File.join(__dir__, 'asc-api.rb')

def api(method, path, body = nil)
  cmd = ['ruby', ASC, method, path]
  cmd << '-' if body
  out, err, status = Open3.capture3(*cmd, stdin_data: body ? body.to_json : '')
  abort "asc-api.rb #{method} #{path} failed: #{err}" unless status.success?
  code = out.lines.first.to_s[/HTTP (\d+)/, 1].to_i
  json = out.split("\n", 2)[1]
  [code, (JSON.parse(json) rescue nil), json]
end

apply = ARGV.include?('--apply')

# Territories
code, terr = api('GET', '/v1/territories?limit=200')
abort "territories lookup failed (HTTP #{code})" unless code == 200
ids = terr['data'].map { |t| t['id'] }
puts "territories: #{ids.length}"

code, iap = api('GET', "/v2/inAppPurchases/#{IAP_ID}")
abort "IAP lookup failed (HTTP #{code})" unless code == 200
puts "IAP #{IAP_ID} #{iap['data']['attributes']['productId']} state=#{iap['data']['attributes']['state']}"

code, avail = api('GET', "/v2/inAppPurchases/#{IAP_ID}/inAppPurchaseAvailability")
has_avail = code == 200 && avail && avail['data']
puts "IAP availability now: #{has_avail ? avail['data']['id'] : 'none'}"

# Version
code, versions = api('GET', "/v1/apps/#{APP_ID}/appStoreVersions?filter%5BversionString%5D=#{VERSION}")
abort "version lookup failed (HTTP #{code})" unless code == 200
version = versions['data'].first or abort "no version #{VERSION}"
vid = version['id']
puts "version #{VERSION} #{vid} state=#{version['attributes']['appStoreState']} copyright=#{version['attributes']['copyright'].inspect}"

unless apply
  puts "dry run: would POST inAppPurchaseAvailabilities (#{ids.length} territories, new ones too) and PATCH copyright to #{COPYRIGHT.inspect}"
  exit 0
end

body = { data: { type: 'inAppPurchaseAvailabilities',
                 attributes: { availableInNewTerritories: true },
                 relationships: {
                   inAppPurchase: { data: { type: 'inAppPurchases', id: IAP_ID } },
                   availableTerritories: { data: ids.map { |i| { type: 'territories', id: i } } }
                 } } }
code, _, raw = api('POST', '/v1/inAppPurchaseAvailabilities', body)
puts "POST availability: HTTP #{code}"
puts raw.to_s[0, 800] unless code == 201

body = { data: { type: 'appStoreVersions', id: vid, attributes: { copyright: COPYRIGHT } } }
code, _, raw = api('PATCH', "/v1/appStoreVersions/#{vid}", body)
puts "PATCH copyright: HTTP #{code}"
puts raw.to_s[0, 800] unless code == 200

# Read back
# (include=availableTerritories with a limit answers 400; read the list itself.)
code, avail = api('GET', "/v2/inAppPurchases/#{IAP_ID}/inAppPurchaseAvailability")
code2, terrs = api('GET', "/v1/inAppPurchaseAvailabilities/#{IAP_ID}/availableTerritories?limit=200")
if code == 200 && code2 == 200
  puts "READ BACK availability: newTerritories=#{avail['data']['attributes']['availableInNewTerritories']} territories=#{terrs['meta']['paging']['total']}"
else
  puts "READ BACK availability: HTTP #{code}/#{code2}"
end
code, v = api('GET', "/v1/appStoreVersions/#{vid}")
puts "READ BACK copyright: #{v['data']['attributes']['copyright'].inspect}" if code == 200
code, iap = api('GET', "/v2/inAppPurchases/#{IAP_ID}")
puts "READ BACK IAP state=#{iap['data']['attributes']['state']}" if code == 200
