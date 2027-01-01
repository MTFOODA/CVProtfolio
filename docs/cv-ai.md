# Gemini CV assistant

Career AI accepts app questions before a CV is selected. The quick actions
for experience, skills and portfolio recommendations send the selected CV's
visible text. The client checks the returned quotation against that text and
rejects any patch in guidance mode. App scope classification is model-based.
Both guidance and editing use the existing edit endpoint. The client passes
the app guide and response schema with each request. Out-of-scope replies
are replaced by local guidance. Selection changes reset the discussion.

Career AI and every CV Builder page share `CvAiService`. They send the requested
CV context to `/api/cv-ai` on the configured share origin. The Cloudflare Worker
validates the user's current Supabase session with Auth before calling Gemini
3.1 Flash-Lite. `GEMINI_API_KEY` is a Worker secret, never a Flutter define, public
asset, source file or mobile credential. This follows Floosy's authenticated
server gateway pattern; it does not call Floosy or access its financial data.

Set the secret in Cloudflare → Workers → cvprotfolio → Settings → Variables and
Secrets, then deploy. Keep the existing Google project on its intended quota
and billing tier. No paid fallback or automatic billing setup is used. Gemini
quotas are not unlimited. The gateway also has a best-effort per-isolate limit
of six generations per minute per user, one simultaneous request per user,
bounded request bodies, timeouts, and one retry for transient failures.

The UI discloses cloud processing before sending. CV text and job descriptions
are sent to Gemini only when the user requests analysis or editing. The gateway
does not store prompts or log CV content, credentials, or provider response text.
Conversation history stays in device storage, separated by account. Gemini's
own data handling depends on the Google project's API tier and terms.

Responses use a JSON schema and are validated again by the client. Proposals
carry their field patch as a bounded JSON string (`dataJson`) to avoid provider
limits on deeply nested whole-CV schemas. The decoded object goes through the
same field/type/date/scope validation as legacy `data` maps; malformed or
ambiguous payloads are rejected before review. Proposals cannot edit design,
ownership, media, visibility or IDs. The builder supports
page scope, whole-CV scope, preview, apply and undo. Career AI saves changes to
the selected CV only, preserving the latest formatting and refusing stale
content or conflicting unfinished drafts. Account changes invalidate replies.

Provider failures or missing configuration show an actionable message without
changing CV content. GET /api/cv-ai/health reports configuration availability
without exposing the key or contacting the provider.
