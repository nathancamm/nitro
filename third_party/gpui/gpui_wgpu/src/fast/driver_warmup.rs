use std::time::Duration;

const HELD_FOR: Duration = Duration::from_secs(10);

/// Loads the Vulkan drivers on another thread, so the first window finds them ready.
/// The instance is held for a while, because the loader unloads a driver with its last instance.
pub fn warm_graphics_drivers() {
    let warmup = std::thread::Builder::new().name("gpu-warmup".into());
    let started = warmup.spawn(|| {
        let instance =
            crate::WgpuContext::instance_for_backends(crate::wgpu::Backends::VULKAN, None);
        let adapters = gpui::block_on(instance.enumerate_adapters(crate::wgpu::Backends::VULKAN));
        log::debug!(
            "the graphics drivers are warm: {} adapter(s)",
            adapters.len()
        );
        drop(adapters);
        std::thread::sleep(HELD_FOR);
        drop(instance);
    });
    if let Err(error) = started {
        log::info!("the graphics drivers couldn't be warmed: {error}");
    }
}
