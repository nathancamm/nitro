F="third_party/gpui/gpui_platform/tests/attached_macos.rs"; s=open(F).read()
i=s.index("    fn a_frame_without_the_fade_hides_its_layer_while_a_later_fade_waits() {"); j=s.index("    const VISIBLE_FADE_ENV",i); t=s[i:j]
def sub(a,b):
    global t
    assert t.count(a)==1,a; t=t.replace(a,b)
sub("            window.draw(&scene)\n","            if waits_drawable { drawn(&*window, &scene) } else { window.draw(&scene) }\n")
sub("        let draw = |alpha: Option<f32>| {",'''        let mode = std::env::var("MODE").unwrap_or_default();
        let waits_drawable = mode.contains("drawable");
        let waits_event = mode.contains("event");
        let state = || { let s = window.debug_state(); (s["composited_groups"]["frames"].as_u64().unwrap_or(0), s["renderer"]["deferred_presents_pending"].as_u64().unwrap_or(99)) };
        let settle = |seconds: f64| if waits_event { assert!(run_main_queue_until(|| state().1 == 0)); } else { run_main_queue(seconds) };
        let draw = |alpha: Option<f32>| {''')
def step(old_draw,old_wait,old_assert,name):
    a=old_draw+old_wait+old_assert
    assert t.count(a)==1,a
    return a,'''        let before = state();
'''+old_draw+'''        let submitted = state();
'''+("        stall.release();\n" if "stall" in old_wait else "")+'''        settle(%s);
        let shown = shows_layer();
        let early = state();
        if shown { println!("%s HIT"); } else {
            run_main_queue_until(|| state().1 == 0);
            run_main_queue(0.1);
            println!("%s MISS layer in frame: {}; still pending after the wait: {}; shown once all presented: {}", submitted.0 > before.0, early.1, shows_layer());
        }
''' % ("0.3" if "stall" in old_wait else "0.15",name,name)
a,b=step("        assert!(draw(Some(0.4)));\n","        run_main_queue(0.15);\n",'        assert!(shows_layer(), "the fading frame shows its layer");\n',"first")
b+='''        while !shows_layer() { assert!(draw(Some(0.4))); run_main_queue(0.1); }
'''
t=t.replace(a,b)
a,b=step('        assert!(draw(Some(0.6)), "the next fade is submitted behind it");\n',"        stall.release();\n        run_main_queue(0.3);\n",'''        assert!(
            shows_layer(),
            "the newest fade shows its layer once the frames behind the stall present"
        );
''',"newest")
b+='''        if !shown { drop(window); drain_window_teardown(platform.as_ref()); return; }
'''
t=t.replace(a,b)
open(F,'w').write(s[:i]+t+s[j:])
