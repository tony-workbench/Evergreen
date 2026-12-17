// Checks the engines, the contract and their scripts: npx eslint@10.17.0 .
const node = ['Buffer', 'URL', 'clearTimeout', 'console', 'globalThis', 'performance', 'process', 'setTimeout', 'structuredClone'];

export default [
  { ignores: ['**/dist/**', '**/node_modules/**', 'app/**', 'marketing/**'] },
  {
    files: ['**/*.mjs'],
    languageOptions: { ecmaVersion: 2025, globals: Object.fromEntries(node.map((name) => [name, 'readonly'])) },
    rules: {
      eqeqeq: ['error', 'smart'],
      'no-cond-assign': 'error',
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
];
