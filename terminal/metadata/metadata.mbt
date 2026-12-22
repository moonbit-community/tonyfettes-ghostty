///|
#derive(Eq, Debug)
struct TerminalMetadataState {
  mut title : String?
  mut pwd : String?
  mut shell_redraws_prompt : @osc.SemanticPromptRedraw
}

///|
pub fn TerminalMetadataState::new() -> TerminalMetadataState {
  { title: None, pwd: None, shell_redraws_prompt: Enabled, }
}

///|
pub fn TerminalMetadataState::title(self : TerminalMetadataState) -> String? {
  self.title
}

///|
pub fn TerminalMetadataState::set_title(
  self : TerminalMetadataState,
  title : String,
) -> Unit {
  if title == "" {
    self.title = None
  } else {
    self.title = Some(title)
  }
}

///|
pub fn TerminalMetadataState::pwd(self : TerminalMetadataState) -> String? {
  self.pwd
}

///|
pub fn TerminalMetadataState::set_pwd(
  self : TerminalMetadataState,
  pwd : String,
) -> Unit {
  if pwd == "" {
    self.pwd = None
  } else {
    self.pwd = Some(pwd)
  }
}

///|
pub fn TerminalMetadataState::shell_redraws_prompt(
  self : TerminalMetadataState,
) -> @osc.SemanticPromptRedraw {
  self.shell_redraws_prompt
}

///|
pub fn TerminalMetadataState::set_shell_redraws_prompt(
  self : TerminalMetadataState,
  value : @osc.SemanticPromptRedraw,
) -> Unit {
  self.shell_redraws_prompt = value
}

///|
pub fn TerminalMetadataState::full_reset(self : TerminalMetadataState) -> Unit {
  self.title = None
  self.pwd = None
  self.shell_redraws_prompt = Enabled
}

///|
pub extend TerminalMetadataState with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend TerminalMetadataState with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend TerminalMetadataState with @debug.Debug::{to_repr}
