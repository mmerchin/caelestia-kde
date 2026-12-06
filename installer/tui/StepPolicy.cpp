#include "StepPolicy.hpp"

namespace {
bool answer_is_true(const std::map<std::string, std::string> &answers,
                    const char *name) {
  const auto it = answers.find(name);
  return it != answers.end() && it->second == "true";
}
} // namespace

namespace StepPolicy {
bool is_skipped(const std::string &script_path,
                const std::map<std::string, std::string> &answers) {
  if (script_path == "scripts/00a-system-update.sh") {
    return answer_is_true(answers, "SKIP_SYSTEM_UPDATE");
  }
  if (script_path == "scripts/05-sddm-theme.sh") {
    return !answer_is_true(answers, "INSTALL_SDDM");
  }
  if (script_path == "scripts/11-optional-apps.sh") {
    static const char *optional_answers[] = {
        "INSTALL_VSCODE", "INSTALL_ZED", "INSTALL_SPICETIFY",
        "INSTALL_DISCORD", "INSTALL_TODOIST", "INSTALL_FIREFOX_THEME",
    };
    for (const char *answer : optional_answers) {
      if (answer_is_true(answers, answer)) {
        return false;
      }
    }
    return true;
  }
  return false;
}
} // namespace StepPolicy
