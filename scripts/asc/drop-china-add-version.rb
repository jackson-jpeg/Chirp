#!/usr/bin/env ruby
# Take China mainland out of ChirpChirps' availability, then add 2.0.0 to the
# unsubmitted review draft that already holds Big Birdhouse. Reads both back.
# NEVER submits: no PATCH of submitted=true anywhere in this file.
#
# Approved by Jackson himself: Inbox b18e8f1e (2026-12-09), "Drop China, add 2.0.0".
# Why: Apple refused 2.0.0 in the draft while China mainland was on (China needs a
# Security Assessment and an AI content declaration).
#
# RUN ON THE MAC:
#   ruby scripts/asc/drop-china-add-version.rb            # dry run
#   ruby scripts/asc/drop-china-add-version.rb --apply

require 'json'
require 'open3'
require 'base64'

APP_ID      = '6761436901'
SUBMISSION  = '6e20c166-51c0-45f0-9f55-0eef38cb3812'
APP_VERSION = '5997aa75-55da-4839-a750-383c9b23ac08' # 2.0.0
ASC         = File.join(__dir__, 'asc-api.rb')

def api(method, path, body = nil)
  cmd = ['ruby', ASC, method, path]
  cmd << '-' if body
  out, err, status = Open3.capture3(*cmd, stdin_data: body || '')
  abort "asc-api.rb #{method} #{path} failed: #{err}" unless status.success?
  code = out.lines.first.to_s[/HTTP (\d+)/, 1].to_i
  json = out.split("\n", 2)[1]
  [code, (JSON.parse(json) rescue nil)]
end

def territory_of(id)
  JSON.parse(Base64.urlsafe_decode64(id + '=' * ((4 - id.length % 4) % 4)))['t']
rescue StandardError
  nil
end

def china_row
  code, list = api('GET', "/v2/appAvailabilities/#{APP_ID}/territoryAvailabilities?limit=200")
  abort "territory list -> HTTP #{code}" unless code == 200
  abort 'territory list has a next page; script reads one page only' if list.dig('links', 'next')
  rows = list['data']
  [rows.find { |r| territory_of(r['id']) == 'CHN' }, rows]
end

def draft
  code, sub = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}?include=items")
  abort "submission -> HTTP #{code}" unless code == 200
  sub
end

def show_draft(sub)
  a = sub['data']['attributes']
  puts "draft #{SUBMISSION}: state=#{a['state']} submittedDate=#{a['submittedDate'].inspect}"
  (sub['included'] || []).each do |it|
    puts "  item #{it['id']} state=#{it.dig('attributes', 'state')}"
  end
end

apply = ARGV.include?('--apply')

# --- Guards ---
sub = draft
show_draft(sub)
abort 'draft already submitted, refusing' if sub['data']['attributes']['submittedDate']
abort "draft state #{sub['data']['attributes']['state']}, refusing" unless
  sub['data']['attributes']['state'] == 'READY_FOR_REVIEW'

code, ver = api('GET', "/v1/appStoreVersions/#{APP_VERSION}")
abort "version -> HTTP #{code}" unless code == 200
vs = ver['data']['attributes']
puts "version #{vs['versionString']} state=#{vs['appStoreState']}"
abort 'not 2.0.0' unless vs['versionString'] == '2.0.0'

chn, rows = china_row
abort 'no China mainland row' unless chn
puts "territories: #{rows.size}, available: #{rows.count { |r| r.dig('attributes', 'available') }}"
puts "China mainland #{chn['id']}: available=#{chn.dig('attributes', 'available')}"

unless apply
  puts "\ndry run: pass --apply to set China mainland unavailable and add 2.0.0 to the draft"
  exit 0
end

# --- 1. China mainland off ---
if chn.dig('attributes', 'available')
  body = { data: { type: 'territoryAvailabilities', id: chn['id'],
                   attributes: { available: false } } }.to_json
  code, res = api('PATCH', "/v1/territoryAvailabilities/#{chn['id']}", body)
  abort "China PATCH -> HTTP #{code}: #{res&.dig('errors')&.map { |e| e['detail'] }&.join('; ')}" unless code == 200
  puts "\nPATCH China mainland -> #{code}"
end
chn, rows = china_row
abort "China mainland still available=#{chn.dig('attributes', 'available')}" if chn.dig('attributes', 'available')
puts "verified: China mainland available=false; still available elsewhere: " \
     "#{rows.count { |r| r.dig('attributes', 'available') }} of #{rows.size}"

# --- 2. Add 2.0.0 to the draft ---
body = { data: { type: 'reviewSubmissionItems', relationships: {
  reviewSubmission: { data: { type: 'reviewSubmissions', id: SUBMISSION } },
  appStoreVersion: { data: { type: 'appStoreVersions', id: APP_VERSION } }
} } }.to_json
code, res = api('POST', '/v1/reviewSubmissionItems', body)
unless code == 201
  abort "add item -> HTTP #{code}: #{res&.dig('errors')&.map { |e| "#{e['code']} #{e['detail']}" }&.join('; ')}"
end
puts "\nPOST reviewSubmissionItem -> #{code} (#{res.dig('data', 'id')})"

sub = draft
show_draft(sub)
abort 'draft got submitted?!' if sub['data']['attributes']['submittedDate']
puts 'not submitted. Done.'
