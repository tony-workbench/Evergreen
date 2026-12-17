// Checks the engines, the contract and their scripts: npx eslint@10.17.0 . (it imports nothing, so it runs without npm ci)
const node = ['Buffer', 'URL', 'clearTimeout', 'console', 'fetch', 'globalThis', 'performance', 'process', 'setTimeout', 'structuredClone'];
// The live demo runs in a browser.
const browser = [
  'CSS',
  'TextEncoder',
  'addEventListener',
  'clearInterval',
  'document',
  'history',
  'innerHeight',
  'location',
  'matchMedia',
  'ResizeObserver',
  'requestAnimationFrame',
  'setInterval',
];

const FUNCTIONS = ['FunctionDeclaration', 'FunctionExpression', 'ArrowFunctionExpression'];
const SOURCES = ['*/src/**/*.mjs'];

// A type in braces may hold braces of its own, so they are counted, not matched.
function afterType(text) {
  if (text[0] !== '{') return null;
  let depth = 0;
  for (let i = 0; i < text.length; i += 1) {
    if (text[i] === '{') depth += 1;
    else if (text[i] === '}') depth -= 1;
    if (depth === 0) return i > 1 ? text.slice(i + 1).trim() : null;
  }
  return null;
}

// The typed tags of one kind in a JSDoc comment, each as the text after its type; a tag without a type is left out.
const typedTags = (comment, tag) =>
  comment
    .replace(/^\s*\* ?/gm, '')
    .split(/^\s*(?=@)/m)
    .filter((part) => part.startsWith(`${tag} `))
    .map((part) => afterType(part.slice(tag.length).trim()))
    .filter((rest) => rest !== null);

// The name a parameter goes by, or null when it is taken apart and may be called anything.
function nameOf(param) {
  if (param.type === 'AssignmentPattern') return nameOf(param.left);
  if (param.type === 'RestElement') return nameOf(param.argument);
  return param.type === 'Identifier' ? param.name : null;
}

const typedExports = {
  meta: { type: 'problem', schema: [], docs: { description: 'Every exported function says the types it takes and returns.' } },
  create(context) {
    const check = (name, fn, statement) => {
      const comment = context.sourceCode.getCommentsBefore(statement).at(-1);
      const text = comment?.type === 'Block' && comment.value.startsWith('*') ? comment.value.slice(1) : '';
      const documented = typedTags(text, '@param')
        .map((rest) => /^\[?([\w$.]+)/.exec(rest)?.[1])
        .filter((param) => param && !param.includes('.'));
      fn.params.forEach((param, i) => {
        const wanted = nameOf(param);
        if (documented[i] === undefined || (wanted !== null && documented[i] !== wanted))
          context.report({
            node: param,
            message: `${name}: parameter ${i + 1} (${wanted ?? 'taken apart'}) needs its own "@param {type} name", in order.`,
          });
      });
      if (!typedTags(text, '@returns').length) context.report({ node: statement, message: `${name} needs "@returns {type}".` });
    };
    // Every function a top-level statement declares: [name, function].
    const functionsOf = (declaration) => {
      if (FUNCTIONS.includes(declaration?.type)) return [[declaration.id?.name ?? 'default', declaration]];
      if (declaration?.type !== 'VariableDeclaration') return [];
      return declaration.declarations.filter((d) => FUNCTIONS.includes(d.init?.type)).map((d) => [d.id.name, d.init]);
    };
    return {
      Program(program) {
        const listed = new Set(
          program.body
            .filter((n) => n.type === 'ExportNamedDeclaration' && !n.source)
            .flatMap((n) => n.specifiers.map((s) => s.local.name)),
        );
        for (const statement of program.body) {
          if (/^Export(Named|Default)Declaration$/.test(statement.type))
            for (const [name, fn] of functionsOf(statement.declaration)) check(name, fn, statement);
          else for (const [name, fn] of functionsOf(statement)) if (listed.has(name)) check(name, fn, statement);
        }
      },
    };
  },
};

export default [
  { ignores: ['**/dist/**', '**/node_modules/**', 'app/Evergreen/**'] },
  {
    files: ['**/*.mjs'],
    languageOptions: { ecmaVersion: 2025, globals: Object.fromEntries(node.map((name) => [name, 'readonly'])) },
    rules: {
      eqeqeq: ['error', 'smart'],
      'no-cond-assign': 'error',
      'no-debugger': 'error',
      'no-dupe-keys': 'error',
      'no-empty': 'error',
      'no-fallthrough': 'error',
      'no-undef': 'error',
      'no-unreachable': 'error',
      'no-unsafe-finally': 'error',
      'no-unused-vars': ['error', { ignoreRestSiblings: true }],
      'no-var': 'error',
      'prefer-const': ['error', { destructuring: 'all' }],
    },
  },
  { files: ['docs/demo/**/*.mjs'], languageOptions: { globals: Object.fromEntries(browser.map((name) => [name, 'readonly'])) } },
  {
    files: SOURCES,
    plugins: { evergreen: { rules: { 'typed-exports': typedExports } } },
    rules: { 'evergreen/typed-exports': 'error', 'no-console': 'error' },
  },
];
