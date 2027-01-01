/// Shared error copy for Career AI and the builder writing assistant.
String cvAiErrorText(String code) => switch (code) {
  'app_only' => 'I can help with this app, your CV, portfolio and job match. Ask about one of these topics.',
  'job_description_size' =>
    'Paste a job description between 20 and 12000 characters.',
  'request_size' => 'Write a request between 1 and 2000 characters.',
  'context_size' => 'The CV context is too large. Work on one section or shorten the job description.',
  'sign_in_required' => 'Sign in again to use the AI assistant.',
  'not_configured' =>
    'Gemini is not configured on the server yet. Your CV has not changed.',
  'provider_configuration' => 'Gemini could not authorize the request. Please check the server API key and its permissions.',
  'provider_request_rejected' => 'Gemini rejected the analysis request. Please try again. Your CV has not changed.',
  'rate_limited' => 'The AI request limit was reached. Wait a little and try again. Your CV has not changed.',
  'network_error' => 'Could not connect to the AI assistant. Check your internet connection and try again.',
  'provider_timeout' =>
    'Gemini took too long to respond. Try again or request a smaller change.',
  'provider_busy' || 'service_unavailable' || 'not_ready' =>
    'The AI service is temporarily unavailable. Please try again shortly.',
  'invalid_assessment' => 'The assistant could not produce a grounded comparison. Try a clearer job description.',
  'invalid_response' ||
  'invalid_proposal' ||
  'generation_failed' ||
  'outside_scope' => 'The assistant could not produce a valid edit. Try one specific change at a time. Your CV has not changed.',
  'cv_changed' => 'This CV changed after the suggestion. Refresh the CV and ask again before applying changes.',
  'draft_conflict' => 'This CV has an unfinished builder draft. Save or discard that draft in CV Builder before applying AI changes.',
  'cv_unavailable' =>
    'The selected CV is no longer available. Choose another CV.',
  'account_changed' => 'The signed-in account changed. Please try again.',
  'cancelled' => 'The AI request was cancelled. Your CV has not changed.',
  'history_load_failed' =>
    'Could not load local conversations. You can start a new chat.',
  'history_save_failed' =>
    'Could not save conversation history on this device.',
  _ => 'The operation could not finish. Your proposed changes are still available; check your connection and try again.',
};
