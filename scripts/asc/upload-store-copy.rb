#!/usr/bin/env ruby
# Puts the 2.0 store copy (fastlane/metadata/en-US/) into App Store Connect for
# version 2.0.0, en-US, then re-reads every field and compares it to the file.
#
#   version localization: description, keywords, promotionalText, whatsNew
#                         (release_notes.txt), marketingUrl, supportUrl
#   app info localization (the editable app info): name, subtitle, privacyPolicyUrl
#
# An App Store Connect write: only with Jackson's own yes for this exact upload.
# `python3 scripts/check_store_copy.py` must pass first (limits, banned words,
# punctuation); run it on the VPS. Submits nothing and touches no review submission.
#
# RUN ON THE MAC (asc-api.rb needs the .p8 in ~/.sanger-build):
#   ruby scripts/asc/upload-store-copy.rb           # dry run: shows what changes
#   ruby scripts/asc/upload-store-copy.rb --apply
#   --no-whats-new  leaves What's New out: Apple refuses it on an app's first release
#                   (409 "Attribute 'whatsNew' cannot be edited at this time"; Jackson 3d2032ec)
require 'json'; require 'open3'

APP_ID  = '6761436901'
VERSION = '2.0.0'
LOCALE  = 'en-US'
ASC     = File.join(__dir__, 'asc-api.rb')
META    = File.expand_path("../../fastlane/metadata/#{LOCALE}", __dir__)

def api(method, path, body = nil)
  cmd = ['ruby', ASC, method, path]
  cmd << '-' if body
  out, err, status = Open3.capture3(*cmd, stdin_data: body || '')
  abort "asc-api.rb #{method} #{path} failed: #{err}" unless status.success?
  code = out.lines.first.to_s[/HTTP (\d+)/, 1].to_i
  json = out.split("\n", 2)[1]
  [code, (JSON.parse(json) rescue nil)]
end

def file(name)
  t = File.read(File.join(META, "#{name}.txt")).strip
  abort "#{name}.txt is empty" if t.empty?
  t
end

apply = ARGV.include?('--apply')

want_version = {
  'description' => file('description'), 'keywords' => file('keywords'),
  'promotionalText' => file('promotional_text'), 'whatsNew' => file('release_notes'),
  'marketingUrl' => file('marketing_url'), 'supportUrl' => file('support_url')
}
want_version.delete('whatsNew') if ARGV.include?('--no-whats-new')
want_info = { 'name' => file('name'), 'subtitle' => file('subtitle'), 'privacyPolicyUrl' => file('privacy_url') }

code, vs = api('GET', "/v1/apps/#{APP_ID}/appStoreVersions?filter%5BversionString%5D=#{VERSION}")
abort "version lookup -> HTTP #{code}" unless code == 200
version = vs['data'].first or abort "no version #{VERSION}"
puts "version #{VERSION} #{version['id']} (#{version.dig('attributes', 'appStoreState')})"

code, locs = api('GET', "/v1/appStoreVersions/#{version['id']}/appStoreVersionLocalizations")
abort "localizations -> HTTP #{code}" unless code == 200
vloc = locs['data'].find { |l| l.dig('attributes', 'locale') == LOCALE } or abort "no #{LOCALE} version localization"

code, infos = api('GET', "/v1/apps/#{APP_ID}/appInfos")
abort "appInfos -> HTTP #{code}" unless code == 200
infos['data'].each { |i| puts "  app info #{i['id']}: #{i['attributes'].slice('state', 'appStoreState')}" }
info = infos['data'].find { |i| !%w[READY_FOR_DISTRIBUTION READY_FOR_SALE].include?(i.dig('attributes', 'state') || i.dig('attributes', 'appStoreState')) }
abort 'no editable app info' unless info
code, ilocs = api('GET', "/v1/appInfos/#{info['id']}/appInfoLocalizations")
abort "appInfoLocalizations -> HTTP #{code}" unless code == 200
iloc = ilocs['data'].find { |l| l.dig('attributes', 'locale') == LOCALE } or abort "no #{LOCALE} app info localization"
puts "editing app info #{info['id']}"

def diff(label, have, want)
  changed = want.select { |k, v| have[k].to_s.strip != v }
  want.each_key { |k| puts "  #{label}.#{k}: #{changed.key?(k) ? 'CHANGES' : 'same'}" }
  changed
end
vchg = diff('version', vloc['attributes'], want_version)
ichg = diff('appInfo', iloc['attributes'], want_info)

unless apply
  puts "dry run: #{vchg.size + ichg.size} field(s) would change; add --apply"
  exit 0
end

unless vchg.empty?
  body = { data: { type: 'appStoreVersionLocalizations', id: vloc['id'], attributes: vchg } }.to_json
  code, res = api('PATCH', "/v1/appStoreVersionLocalizations/#{vloc['id']}", body)
  abort "version localization PATCH -> HTTP #{code}: #{res}" unless code == 200
end
unless ichg.empty?
  body = { data: { type: 'appInfoLocalizations', id: iloc['id'], attributes: ichg } }.to_json
  code, res = api('PATCH', "/v1/appInfoLocalizations/#{iloc['id']}", body)
  abort "app info localization PATCH -> HTTP #{code}: #{res}" unless code == 200
end

# Read back and compare every field to the file.
_, v2 = api('GET', "/v1/appStoreVersionLocalizations/#{vloc['id']}")
_, i2 = api('GET', "/v1/appInfoLocalizations/#{iloc['id']}")
bad = want_version.reject { |k, v| v2.dig('data', 'attributes', k).to_s.strip == v }.keys +
      want_info.reject { |k, v| i2.dig('data', 'attributes', k).to_s.strip == v }.keys
abort "read-back differs from the files: #{bad.join(', ')}" unless bad.empty?
puts "read back: all #{want_version.size + want_info.size} fields match fastlane/metadata/#{LOCALE}"
