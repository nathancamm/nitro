use ardia_ui::report::state::ReportCommand;

use crate::coordinator::AppCoordinator;

pub const ENDPOINT_ENV: &str = "ARDIA_FEEDBACK_URL";

const UNSET_ENDPOINT: Option<&str> = if cfg!(test) {
    Some("http://stub/api/feedback")
} else {
    None
};

pub fn endpoint() -> Option<String> {
    std::env::var(ENDPOINT_ENV)
        .ok()
        .filter(|u| !u.is_empty())
        .or_else(|| UNSET_ENDPOINT.map(str::to_owned))
}

impl AppCoordinator {
    pub(crate) fn run_report_command(&self, command: ReportCommand) {
        if endpoint().is_none()
            && let ReportCommand::Open { window, .. } = &command
        {
            let url = crate::menu_bridge::REPORT_PROBLEM_URL;
            if let Err(problem) = self.open_in_tab_of(Some(window.clone()), url) {
                log::warn!("the report page couldn't open: {problem}");
            }
            return;
        }
        self.start_report().command(command);
    }
}
