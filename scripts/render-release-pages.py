#!/usr/bin/env python3
"""Render public-ready static privacy/support pages from the bundled policy."""
from pathlib import Path
import html
import json

root = Path(__file__).resolve().parent.parent
policy = json.loads((root / 'LocationRecap/Resources/PrivacyPolicy.json').read_text())
site = root / 'release/site'
site.mkdir(parents=True, exist_ok=True)
e = html.escape
style = '''<style>
:root{color-scheme:light dark;--bg:#fafcfb;--fg:#142b2e;--muted:#455b5e;--accent:#006d68;--line:#c9d6d5}
@media(prefers-color-scheme:dark){:root{--bg:#071a1e;--fg:#f1f8f7;--muted:#b3c7c6;--accent:#31ddd4;--line:#355357}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:17px/1.65 system-ui,-apple-system,sans-serif}
main{max-width:72ch;margin:auto;padding:48px 24px 64px}h1{font-size:2.1rem;line-height:1.15;margin:24px 0 16px}h2{font-size:1.2rem;line-height:1.3;margin:36px 0 10px}p{margin:0 0 16px}a{color:var(--accent);text-underline-offset:3px}a:focus-visible{outline:3px solid var(--accent);outline-offset:4px}nav{display:flex;gap:24px;flex-wrap:wrap;margin-bottom:32px}footer{margin-top:40px;border-top:1px solid var(--line);padding-top:20px}.muted{color:var(--muted)}::selection{background:var(--accent);color:var(--bg)}li{margin-bottom:10px}
</style>'''
def page(title, body):
    return '<!doctype html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>' + e(title) + ' · Location Recap</title>' + style + '</head><body><main><nav aria-label="Site"><a href="index.html">Location Recap support</a><a href="privacy.html">Privacy policy</a></nav>' + body + '<footer><p class="muted">Location Recap beta · iPhone · iOS 17 or later</p></footer></main></body></html>\n'
body = '<h1>Privacy policy</h1><p class="muted">Updated ' + e(policy['updated']) + '</p>'
for section in policy['sections']:
    body += '<section><h2>' + e(section['heading']) + '</h2><p>' + e(section['body']) + '</p></section>'
if policy.get('contactEmail'):
    body += '<p><a href="mailto:' + e(policy['contactEmail'], quote=True) + '">' + e(policy['contactEmail']) + '</a></p>'
body += '<h2>Apple services</h2><ul>' + ''.join('<li><a href="' + e(link['url'], quote=True) + '">' + e(link['title']) + '</a></li>' for link in policy['links']) + '</ul>'
(site / 'privacy.html').write_text(page('Privacy policy', body))
contact = ('Email <a href="mailto:' + e(policy['contactEmail'], quote=True) + '">' + e(policy['contactEmail']) + '</a>.' if policy.get('contactEmail') else 'Use Send Beta Feedback for Location Recap in TestFlight.')
support = '''<h1>Location Recap support</h1><p>Understand time spent at places and in cities or regions. Your history stays in the app on your iPhone; Apple Maps handles map content and location lookups.</p>
<section><h2>Start capturing</h2><ol><li>Open Capture and tap Enable capture / request Always.</li><li>Allow While Using, then request Always using the same control. If iOS delays the upgrade, open the app’s location settings and choose Always.</li><li>Enable Precise Location. Return to your Home Screen and use the phone normally.</li></ol></section>
<section><h2>Why is a visit missing or still open?</h2><p>Apple detects stops and may report them later. Brief stops can be missed. An open stay is estimated until a departure arrives. Force-quitting or unavailable monitoring can leave gaps; reopen the app to resume.</p></section>
<section><h2>How do I edit a saved place’s radius?</h2><p>Open an assigned visit, adjust Matching radius and tap Save changes. This edits the existing saved place. The circle helps match visits; it does not control Apple’s arrival or departure detection.</p></section>
<section><h2>How do city time and travel work?</h2><p>Geography uses independent location readings and monitored-area estimates, including stationary time. Travel is inferred between visits, not a verified route or transport mode. The Map and Recap share period and travel controls.</p></section>
<section><h2>Try the app without location access</h2><p>Choose Sample day or Travel replay in Recap’s Data picker. These are labeled synthetic examples and do not change real history.</p></section>
<section><h2>Stop capture or delete data</h2><p>Disable capture in the app or revoke permission in iPhone Settings. To remove local history, use Delete App in iPhone Settings; Offload App retains data. Manage any device or iCloud backups separately.</p></section>
<section><h2>Beta updates and feedback</h2><p>Install updates through TestFlight. Enable automatic updates there if desired. Each beta build expires after 90 days. Report the iOS version, approximate event times and steps to reproduce; screenshots may contain private locations.</p><p>''' + contact + '''</p></section>'''
(site / 'index.html').write_text(page('Support', support))
print('Rendered privacy.html and index.html from the bundled privacy policy')
