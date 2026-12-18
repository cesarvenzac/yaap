// Runs popup.js outside macOS by standing in for the JXA globals it uses
// (Application, ObjC, $) with scripted dialog answers.
//   node spike/test/popup.test.js

'use strict';
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const vm = require('vm');

const source = fs.readFileSync(path.join(__dirname, '..', 'plugin', 'scripts', 'popup.js'), 'utf8');

// script: list of answers, consumed in order by displayDialog / chooseFromList.
function runPopup(role, payload, script) {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'yaap-test-')), 'payload.json');
  fs.writeFileSync(file, JSON.stringify(payload));
  const calls = [];
  const app = {
    includeStandardAdditions: false,
    activate() {},
    displayDialog(message, options) {
      calls.push({ kind: 'dialog', message, options });
      const next = script.shift();
      if (next instanceof Error) throw next;
      return next;
    },
    chooseFromList(items, options) {
      calls.push({ kind: 'list', items, options });
      const next = script.shift();
      return typeof next === 'function' ? next(items) : next;
    },
  };
  const context = vm.createContext({
    Application: { currentApplication: () => app },
    ObjC: { import() {}, unwrap: (x) => x },
    $: {
      NSUTF8StringEncoding: 4,
      NSString: { stringWithContentsOfFileEncodingError: (p) => fs.readFileSync(p, 'utf8') },
    },
  });
  vm.runInContext(source, context);
  const out = context.run([role, file]);
  return { out: out ? JSON.parse(out) : null, calls };
}

const bash = {
  hook_event_name: 'PermissionRequest',
  cwd: '/Users/me/projects/demo',
  tool_name: 'Bash',
  tool_input: { command: 'npm run lint', description: 'Lint' },
  permission_suggestions: [
    { type: 'addRules', rules: [{ toolName: 'Bash', ruleContent: 'npm run lint' }], behavior: 'allow', destination: 'localSettings' },
    { type: 'setMode', mode: 'acceptEdits', destination: 'session' },
  ],
};

const tests = {
  'Allow returns behavior allow'() {
    const { out, calls } = runPopup('permission', bash, [{ buttonReturned: 'Allow', gaveUp: false }]);
    assert.deepStrictEqual(out, { hookSpecificOutput: { hookEventName: 'PermissionRequest', decision: { behavior: 'allow' } } });
    assert.match(calls[0].message, /Claude wants to use Bash/);
    assert.match(calls[0].message, /npm run lint/);
    assert.match(calls[0].options.withTitle, /demo$/);
  },

  'Deny returns behavior deny with a message'() {
    const { out } = runPopup('permission', bash, [{ buttonReturned: 'Deny', gaveUp: false }]);
    assert.strictEqual(out.hookSpecificOutput.decision.behavior, 'deny');
    assert.ok(out.hookSpecificOutput.decision.message);
  },

  'More… then a suggestion returns allow with that suggestion'() {
    const { out, calls } = runPopup('permission', bash, [
      { buttonReturned: 'More…', gaveUp: false },
      (items) => [items[0]],
    ]);
    assert.match(calls[1].items[0], /^1\. Always allow: Bash\(npm run lint\) · saved to localSettings$/);
    assert.match(calls[1].items[1], /^2\. Switch to acceptEdits mode/);
    assert.deepStrictEqual(out.hookSpecificOutput.decision, {
      behavior: 'allow',
      updatedPermissions: [bash.permission_suggestions[0]],
    });
  },

  'More… then "answer in Claude" returns nothing'() {
    const { out } = runPopup('permission', bash, [
      { buttonReturned: 'More…', gaveUp: false },
      (items) => [items[items.length - 1]],
    ]);
    assert.strictEqual(out, null);
  },

  'More… then cancel returns nothing'() {
    const { out } = runPopup('permission', bash, [{ buttonReturned: 'More…', gaveUp: false }, false]);
    assert.strictEqual(out, null);
  },

  'a dialog that gives up returns nothing'() {
    const { out } = runPopup('permission', bash, [{ buttonReturned: '', gaveUp: true }]);
    assert.strictEqual(out, null);
  },

  'a dialog error returns nothing'() {
    const { out } = runPopup('permission', bash, [new Error('User canceled. (-128)')]);
    assert.strictEqual(out, null);
  },

  'Edit requests show the file and both sides'() {
    const edit = {
      hook_event_name: 'PermissionRequest', cwd: '/tmp/x', tool_name: 'Edit',
      tool_input: { file_path: '/tmp/x/a.txt', old_string: 'old line', new_string: 'new line' },
    };
    const { calls } = runPopup('permission', edit, [{ buttonReturned: 'Deny', gaveUp: false }]);
    assert.match(calls[0].message, /a\.txt[\s\S]*− old line[\s\S]*\+ new line/);
  },

  'long input is clipped'() {
    const big = Object.assign({}, bash, { tool_input: { command: 'x'.repeat(5000) } });
    const { calls } = runPopup('permission', big, [{ buttonReturned: 'Deny', gaveUp: false }]);
    assert.ok(calls[0].message.length < 1100);
    assert.match(calls[0].message, /more characters/);
  },

  'questions: answers keyed by question text, multi-select joined'() {
    const ask = {
      hook_event_name: 'PreToolUse', tool_name: 'AskUserQuestion',
      tool_input: {
        questions: [
          { question: 'Favourite colour?', header: 'Colour', multiSelect: false,
            options: [{ label: 'Red', description: '' }, { label: 'Green', description: '' }] },
          { question: 'Which fruits?', header: 'Fruit', multiSelect: true,
            options: [{ label: 'Apple', description: '' }, { label: 'Banana', description: '' }, { label: 'Cherry', description: '' }] },
        ],
      },
    };
    const { out, calls } = runPopup('ask', ask, [['Green'], ['Apple', 'Cherry']]);
    assert.strictEqual(calls[1].options.multipleSelectionsAllowed, true);
    const spec = out.hookSpecificOutput;
    assert.strictEqual(spec.hookEventName, 'PreToolUse');
    assert.strictEqual(spec.permissionDecision, 'allow');
    assert.deepStrictEqual(spec.updatedInput.questions, ask.tool_input.questions);
    assert.deepStrictEqual(spec.updatedInput.answers, { 'Favourite colour?': 'Green', 'Which fruits?': 'Apple, Cherry' });
  },

  'questions: cancelling any question returns nothing'() {
    const ask = {
      hook_event_name: 'PreToolUse', tool_name: 'AskUserQuestion',
      tool_input: { questions: [{ question: 'Q?', header: 'H', options: [{ label: 'A' }] }] },
    };
    const { out } = runPopup('ask', ask, [false]);
    assert.strictEqual(out, null);
  },
};

let failed = 0;
for (const [name, test] of Object.entries(tests)) {
  try {
    test();
    console.log('ok   ' + name);
  } catch (e) {
    failed++;
    console.log('FAIL ' + name + '\n     ' + e.message.split('\n').join('\n     '));
  }
}
console.log(failed ? `\n${failed} failed` : '\nall passed');
process.exit(failed ? 1 : 0);
