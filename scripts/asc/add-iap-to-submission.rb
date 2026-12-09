#!/usr/bin/env ruby
# Adds Big Birdhouse's first version (inAppPurchaseVersion) to 2.0.0's open review
# submission (the UNRESOLVED_ISSUES one that already holds 2.0.0), so one submission
# holds the app version and its first in-app purchase. The site's "Add for Review"
# only makes new drafts, which cannot be submitted without an app version.
#
# A review-submission write: only with Jackson's own yes for this exact add.
# It does NOT submit: no PATCH submitted:true anywhere in this file.
#
# RUN ON THE MAC (asc-api.rb needs the .p8 in ~/.sanger-build):
#   ruby scripts/asc/add-iap-to-submission.rb           # dry run
#   ruby scripts/asc/add-iap-to-submission.rb --apply
require 'json'; require 'open3'

APP_ID      = '6761436901'
SUBMISSION  = 'd958fab8-9054-4dc8-a925-7f79de1f622d'
IAP_VERSION = '4c68a35e-843b-42af-b143-486c9df609d1'   # Big Birdhouse (6836146019), version 1
APP_VERSION = '5997aa75-55da-4839-a750-383c9b23ac08'   # 2.0.0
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

def items
  code, res = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}/items?include=appStoreVersion,inAppPurchaseVersion")
  abort "items -> HTTP #{code}" unless code == 200
  res['data'].map do |i|
    r = i['relationships']
    { id: i['id'], state: i.dig('attributes', 'state'),
      app: r.dig('appStoreVersion', 'data', 'id'), iap: r.dig('inAppPurchaseVersion', 'data', 'id') }
  end
end

apply = ARGV.include?('--apply')

code, sub = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}")
abort "submission -> HTTP #{code}" unless code == 200
state = sub.dig('data', 'attributes', 'state')
puts "submission #{SUBMISSION}: #{state}"
abort "refusing: submission is #{state}, expected UNRESOLVED_ISSUES" unless state == 'UNRESOLVED_ISSUES'

now = items
now.each { |i| puts "  item #{i[:state]} app=#{i[:app] || '-'} iap=#{i[:iap] || '-'}" }
abort 'refusing: 2.0.0 is not in this submission' unless now.any? { |i| i[:app] == APP_VERSION }
if now.any? { |i| i[:iap] == IAP_VERSION }
  puts 'Big Birdhouse is already in this submission; nothing to do'
  exit 0
end

unless apply
  puts "dry run: would add inAppPurchaseVersion #{IAP_VERSION} to #{SUBMISSION}; add --apply"
  exit 0
end

body = { data: { type: 'reviewSubmissionItems', relationships: {
  reviewSubmission: { data: { type: 'reviewSubmissions', id: SUBMISSION } },
  inAppPurchaseVersion: { data: { type: 'inAppPurchaseVersions', id: IAP_VERSION } } } } }.to_json
code, res = api('POST', '/v1/reviewSubmissionItems', body)
abort "add -> HTTP #{code}: #{res}" unless code == 201
puts "POST reviewSubmissionItems -> 201"

after = items
after.each { |i| puts "  read back: item #{i[:state]} app=#{i[:app] || '-'} iap=#{i[:iap] || '-'}" }
abort 'NOT added: read-back has no Big Birdhouse item' unless after.any? { |i| i[:iap] == IAP_VERSION }
code, s2 = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}")
puts "submission state now: #{s2.dig('data', 'attributes', 'state')} (not submitted)"
