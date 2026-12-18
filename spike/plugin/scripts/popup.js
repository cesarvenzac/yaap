// popup.js: the Phase 0 prototype dialog, in macOS JavaScript for Automation.
//
//   osascript -l JavaScript popup.js <permission|ask> <payload-file>
//
// Prints the hook's decision JSON on stdout, or nothing so Claude Code shows
// its own prompt. The real Yaap panel will not steal focus; this dialog does.

var TITLE = 'Yaap spike';
var ANSWER_IN_CLAUDE = 'Answer in Claude instead';
var GIVE_UP_AFTER = 580; // seconds, just under the hook's 600 s timeout

function readFile(path) {
  ObjC.import('Foundation');
  var s = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
  return ObjC.unwrap(s);
}

function clip(text, max) {
  text = text == null ? '' : String(text);
  return text.length > max ? text.slice(0, max) + '\n… (' + (text.length - max) + ' more characters)' : text;
}

function projectName(req) {
  if (!req.cwd) return '';
  var parts = String(req.cwd).split(/[\\/]/).filter(Boolean);
  return parts.length ? parts[parts.length - 1] : '';
}

function describeRequest(req) {
  var tool = req.tool_name || 'a tool';
  var input = req.tool_input || {};
  var detail;
  if (tool === 'Bash' && input.command != null) {
    detail = input.command;
  } else if (input.file_path && input.old_string != null) {
    detail = input.file_path + '\n\n− ' + clip(input.old_string, 300) + '\n+ ' + clip(input.new_string, 300);
  } else if (input.file_path) {
    detail = input.file_path;
  } else if (input.url) {
    detail = input.url;
  } else {
    detail = JSON.stringify(input, null, 2);
  }
  var server = req.mcp_server ? ' (MCP server: ' + req.mcp_server + ')' : '';
  return 'Claude wants to use ' + tool + server + '\n\n' + clip(detail, 900);
}

function describeSuggestion(s) {
  var where = s.destination ? ' · saved to ' + s.destination : '';
  if (s.type === 'addRules' && s.rules) {
    var rules = s.rules.map(function (r) {
      return r.ruleContent ? r.toolName + '(' + r.ruleContent + ')' : r.toolName;
    }).join(', ');
    return 'Always ' + (s.behavior || 'allow') + ': ' + rules + where;
  }
  if (s.type === 'setMode') return 'Switch to ' + s.mode + ' mode' + where;
  if (s.type === 'addDirectories') return 'Allow access to ' + (s.directories || []).join(', ') + where;
  return JSON.stringify(s);
}

function permissionOutput(behavior, extra) {
  var decision = { behavior: behavior };
  for (var k in (extra || {})) decision[k] = extra[k];
  return { hookSpecificOutput: { hookEventName: 'PermissionRequest', decision: decision } };
}

// Returns the dialog result, or null if it was dismissed or failed.
function dialog(app, message, options) {
  try {
    return app.displayDialog(message, options);
  } catch (e) {
    return null;
  }
}

function choose(app, items, options) {
  try {
    var picked = app.chooseFromList(items, options);
    return picked === false ? null : picked;
  } catch (e) {
    return null;
  }
}

function permissionDialog(app, req) {
  var title = TITLE + (projectName(req) ? ' · ' + projectName(req) : '');
  var r = dialog(app, describeRequest(req), {
    withTitle: title,
    buttons: ['More…', 'Deny', 'Allow'],
    defaultButton: 'Allow',
    givingUpAfter: GIVE_UP_AFTER
  });
  if (!r || r.gaveUp) return null;
  if (r.buttonReturned === 'Allow') return permissionOutput('allow');
  if (r.buttonReturned === 'Deny') return permissionOutput('deny', { message: 'Denied from the Yaap spike dialog.' });

  // "More…": the "always allow" suggestions Claude Code sent, plus a way out.
  var suggestions = req.permission_suggestions || [];
  var items = suggestions.map(function (s, i) { return (i + 1) + '. ' + describeSuggestion(s); });
  items.push(ANSWER_IN_CLAUDE);
  var picked = choose(app, items, {
    withTitle: title,
    withPrompt: suggestions.length ? 'Allow and remember:' : 'Claude Code sent no "always allow" suggestions.',
    defaultItems: [items[0]],
    okButtonName: 'Choose',
    cancelButtonName: 'Cancel'
  });
  if (!picked || picked[0] === ANSWER_IN_CLAUDE) return null;
  var index = parseInt(picked[0], 10) - 1;
  if (!(index >= 0 && index < suggestions.length)) return null;
  return permissionOutput('allow', { updatedPermissions: [suggestions[index]] });
}

function askDialog(app, req) {
  var input = req.tool_input || {};
  var questions = input.questions || [];
  if (!questions.length) return null;
  var answers = {};
  for (var i = 0; i < questions.length; i++) {
    var q = questions[i];
    var labels = (q.options || []).map(function (o) { return o.label; });
    if (!labels.length) return null;
    var picked = choose(app, labels, {
      withTitle: TITLE + ' · ' + (q.header || 'Question'),
      withPrompt: q.question,
      multipleSelectionsAllowed: !!q.multiSelect,
      defaultItems: [labels[0]],
      okButtonName: 'Answer',
      cancelButtonName: ANSWER_IN_CLAUDE
    });
    if (!picked) return null;
    answers[q.question] = picked.join(', ');
  }
  // updatedInput replaces the whole input, so keep every field Claude sent.
  var updated = {};
  for (var k in input) updated[k] = input[k];
  updated.answers = answers;
  return {
    hookSpecificOutput: {
      hookEventName: 'PreToolUse',
      permissionDecision: 'allow',
      updatedInput: updated
    }
  };
}

function run(argv) {
  var role = argv[0];
  var req = JSON.parse(readFile(argv[1]));
  var app = Application.currentApplication();
  app.includeStandardAdditions = true;
  try { app.activate(); } catch (e) { /* the dialog still shows, maybe behind */ }
  var out = role === 'ask' ? askDialog(app, req) : permissionDialog(app, req);
  return out ? JSON.stringify(out) : '';
}
