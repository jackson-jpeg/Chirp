#!/usr/bin/env ruby
# Take 2.0.0 out of review draft 6e20c166, upload the 2.0 store copy
# (upload-store-copy.rb --apply), then put 2.0.0 back. Reads each step back.
# 2.0.0 goes back in even if the upload fails. NEVER submits.
#
# Why: while 2.0.0 sits in the draft Apple locks its listing (409 "Attribute
# 'whatsNew' cannot be edited at this time").
# Approved by Jackson himself: Inbox 0c78d386 (2026-12-10), "Out, upload, back in".
#
# RUN ON THE MAC:
#   ruby scripts/asc/copy-out-and-back.rb            # dry run
#   ruby scripts/asc/copy-out-and-back.rb --apply

require 'json'
require 'open3'

SUBMISSION  = '6e20c166-51c0-45f0-9f55-0eef38cb3812'
APP_VERSION = '5997aa75-55da-4839-a750-383c9b23ac08' # 2.0.0
IAP_VERSION = '4c68a35e-843b-42af-b143-486c9df609d1' # Big Birdhouse v1
ASC         = File.join(__dir__, 'asc-api.rb')
UPLOAD      = File.join(__dir__, 'upload-store-copy.rb')

def api(method, path, body = nil)
  cmd = ['ruby', ASC, method, path]
  cmd << '-' if body
  out, err, status = Open3.capture3(*cmd, stdin_data: body || '')
  abort "asc-api.rb #{method} #{path} failed: #{err}" unless status.success?
  code = out.lines.first.to_s[/HTTP (\d+)/, 1].to_i
  json = out.split("\n", 2)[1]
  [code, (JSON.parse(json) rescue nil)]
end

def errs(res)
  res&.dig('errors')&.map { |e| "#{e['code']} #{e['detail']}" }&.join('; ')
end

def draft
  code, sub = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}")
  abort "submission -> HTTP #{code}" unless code == 200
  code, items = api('GET', "/v1/reviewSubmissions/#{SUBMISSION}/items?include=appStoreVersion,inAppPurchaseVersion&fields[reviewSubmissionItems]=state,appStoreVersion,inAppPurchaseVersion")
  abort "items -> HTTP #{code}" unless code == 200
  [sub['data']['attributes'], items['data']]
end

def show(label)
  a, items = draft
  abort 'draft got submitted?!' if a['submittedDate']
  puts "#{label}: draft state=#{a['state']} submittedDate=nil"
  items.each do |it|
    v = it.dig('relationships', 'appStoreVersion', 'data', 'id')
    i = it.dig('relationships', 'inAppPurchaseVersion', 'data', 'id')
    puts "  item #{v ? "appStoreVersion #{v}" : "iapVersion #{i}"} state=#{it.dig('attributes', 'state')}"
  end
  items
end

def version_state
  _, v = api('GET', "/v1/appStoreVersions/#{APP_VERSION}")
  v.dig('data', 'attributes', 'appStoreState')
end

def version_item(items)
  items.find { |it| it.dig('relationships', 'appStoreVersion', 'data', 'id') == APP_VERSION }
end

def add_back
  body = { data: { type: 'reviewSubmissionItems', relationships: {
    reviewSubmission: { data: { type: 'reviewSubmissions', id: SUBMISSION } },
    appStoreVersion: { data: { type: 'appStoreVersions', id: APP_VERSION } }
  } } }.to_json
  code, res = api('POST', '/v1/reviewSubmissionItems', body)
  abort "ADD BACK FAILED -> HTTP #{code}: #{errs(res)} (2.0.0 is OUT of the draft)" unless code == 201
  puts "\nPOST 2.0.0 back into the draft -> #{code}"
end

apply = ARGV.include?('--apply')

items = show('before')
abort 'Big Birdhouse not in the draft, refusing' unless
  items.any? { |it| it.dig('relationships', 'inAppPurchaseVersion', 'data', 'id') == IAP_VERSION }
item = version_item(items) or abort '2.0.0 not in the draft, refusing'
puts "2.0.0 state=#{version_state}"

unless apply
  puts "\ndry run: pass --apply to take 2.0.0 out, upload the copy, put 2.0.0 back"
  exit 0
end

# --- 1. Out ---
code, res = api('DELETE', "/v1/reviewSubmissionItems/#{item['id']}")
abort "remove 2.0.0 -> HTTP #{code}: #{errs(res)}" unless [200, 204].include?(code)
puts "\nDELETE 2.0.0 item -> #{code}"
items = show('after out')
abort '2.0.0 still in the draft' if version_item(items)
puts "2.0.0 state=#{version_state}"

# --- 2. Upload (Jackson's d2306bf3 and 0c78d386) ---
out, status = Open3.capture2e('ruby', UPLOAD, '--apply')
puts "\n--- upload-store-copy.rb --apply ---\n#{out}--- exit #{status.exitstatus} ---"
uploaded = status.success?

# --- 3. Back in, whatever happened above ---
add_back
items = show('after back in')
abort '2.0.0 NOT back in the draft' unless version_item(items)
puts "2.0.0 state=#{version_state}"

abort 'UPLOAD FAILED (2.0.0 is back in the draft; nothing submitted)' unless uploaded
puts 'copy uploaded and read back; 2.0.0 back in the draft; not submitted. Done.'
