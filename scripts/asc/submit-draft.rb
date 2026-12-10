#!/usr/bin/env ruby
# Send review draft 6e20c166 (ChirpChirps 2.0.0 + Big Birdhouse) to App Review,
# then read it back. Jackson's own Approve: Inbox 6d7ace7b (2026-12-10),
# "Send to App Review"; the lead's go to send it by API.
#
# RUN ON THE MAC:
#   ruby scripts/asc/submit-draft.rb            # dry run: checks only
#   ruby scripts/asc/submit-draft.rb --apply

require 'json'
require 'open3'

SUBMISSION  = '6e20c166-51c0-45f0-9f55-0eef38cb3812'
APP_VERSION = '5997aa75-55da-4839-a750-383c9b23ac08' # 2.0.0
IAP_VERSION = '4c68a35e-843b-42af-b143-486c9df609d1' # Big Birdhouse v1
BUILD       = '202612071800'
IN_FLIGHT   = %w[WAITING_FOR_REVIEW IN_REVIEW].freeze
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

def read_draft
  _, sub = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}")
  _, items = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}/items?include=appStoreVersion,inAppPurchaseVersion" \
                        '&fields[reviewSubmissionItems]=state,appStoreVersion,inAppPurchaseVersion')
  a = sub['data']['attributes']
  puts "draft #{SUBMISSION}: state=#{a['state']} submittedDate=#{a['submittedDate'].inspect}"
  items['data'].each do |it|
    v = it.dig('relationships', 'appStoreVersion', 'data', 'id')
    i = it.dig('relationships', 'inAppPurchaseVersion', 'data', 'id')
    puts "  #{v ? "appStoreVersion #{v}" : "iapVersion #{i}"} state=#{it.dig('attributes', 'state')}"
  end
  [a, items['data']]
end

apply = ARGV.include?('--apply')

a, items = read_draft
if IN_FLIGHT.include?(a['state'])
  puts 'already in Apple\'s queue; nothing to do'
  exit 0
end
abort "draft state #{a['state']}, expected READY_FOR_REVIEW" unless a['state'] == 'READY_FOR_REVIEW'
abort 'draft must hold exactly 2.0.0 and Big Birdhouse' unless items.size == 2 &&
  items.any? { |it| it.dig('relationships', 'appStoreVersion', 'data', 'id') == APP_VERSION } &&
  items.any? { |it| it.dig('relationships', 'inAppPurchaseVersion', 'data', 'id') == IAP_VERSION }
_, b = api('GET', "/v1/appStoreVersions/#{APP_VERSION}/build")
abort "2.0.0 holds build #{b.dig('data', 'attributes', 'version').inspect}, expected #{BUILD}" unless
  b.dig('data', 'attributes', 'version') == BUILD
puts "2.0.0 holds build #{BUILD}"

unless apply
  puts "\ndry run: pass --apply to send the draft to App Review"
  exit 0
end

body = { data: { type: 'reviewSubmissions', id: SUBMISSION, attributes: { submitted: true } } }.to_json
code, res = api('PATCH', "/v1/reviewSubmissions/#{SUBMISSION}", body)
abort "submit -> HTTP #{code}: #{res&.dig('errors')&.map { |e| "#{e['code']} #{e['detail']}" }&.join('; ')}" unless code == 200
puts "\nPATCH submitted=true -> #{code}"

a, = read_draft
abort "NOT in Apple's queue: state #{a['state'].inspect}" unless IN_FLIGHT.include?(a['state'])
puts "in Apple's queue: #{a['state']}, submitted #{a['submittedDate']}"
