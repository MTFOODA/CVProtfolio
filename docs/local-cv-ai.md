The CV assistant runs Qwen2.5 1.5B Instruct (Q4_K_M) on the user's device through
llamadart. There is no cloud inference endpoint, API key, paid quota or cloud
fallback. The only external transfer is the model download from Hugging Face.
The UI asks the user to download/load it before starting. Downloads and model
loads can be cancelled; an idle model can be unloaded to release memory.

Model: https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF (Apache 2.0).
Revision: `91cad51170dc346986eccefdc2dd33a9da36ead9`.
File: `qwen2.5-1.5b-instruct-q4_k_m.gguf`, 1,117,320,736 bytes.
Native downloads are checked against the SHA-256 pinned in `LocalCvAi`.
The web runtime caches the revision-specific URL in browser storage; its URL
loader does not support an application-supplied checksum. Clearing browser/app
storage removes downloaded models. Memory and speed depend on hardware;
4 GB RAM is a recommendation, not a compatibility guarantee.

The browser bridge is generated, not committed. Run `flutter pub get`, then
`dart run llamadart:web_setup` before building web. `tools/deploy_web.ps1` does
this automatically. `dart run llamadart:web_setup --check` verifies its pinned
assets offline. WebGPU is used where supported; browser WASM fallback may be
slower. The bridge includes single-threaded variants, so the app does not need
cross-origin isolation headers that could interfere with OAuth popup flows.
Native builds bundle only the llama.cpp CPU runtime, not unused image/audio or
LiteRT engines. Device/backend failures surface in the assistant and do not
block the CV builder.

Every builder page opens the same assistant with a page-scoped context. The
user can select the whole CV. Contexts exceeding the local token budget are
rejected instead of being silently truncated. Each request is independent;
there is no hidden cross-document conversation history. Suggestions are typed
patches against existing IDs. They cannot change document design, ownership,
media, visibility or IDs. All operations validate atomically before review and
application. Partial edits preserve other content. Applying updates the normal
builder draft; Undo restores the pre-apply snapshot. Saving the CV remains the
normal explicit builder action. Generated claims must be reviewed by the user.

Tests: `flutter test test/cv_ai_test.dart`. For actual local inference set
`CV_AI_MODEL` to the local GGUF path and run
`flutter test test/local_cv_ai_inference_test.dart`. Normal test runs neither
download model weights nor require suitable hardware.
