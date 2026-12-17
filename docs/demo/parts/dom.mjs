// Building elements by hand: text goes in as text, never as HTML.

const SVG = 'http://www.w3.org/2000/svg';

/**
 * An element.
 *
 * @param {string} tag - `div`, or `button.primary` with classes.
 * @param {Record<string, any>} [props] - Attributes; `click` and the like are listeners when they are functions.
 * @param {...any} children - Elements and text; empty ones are left out.
 * @returns {HTMLElement} The element.
 */
export const h = (tag, props = {}, ...children) => make(document.createElement(tag.split('.')[0]), tag, props, children);

/** The same for a drawing. @returns {SVGElement} */
export const s = (tag, props = {}, ...children) => make(document.createElementNS(SVG, tag.split('.')[0]), tag, props, children);

function make(element, tag, props, children) {
  const classes = tag.split('.').slice(1).join(' ');
  if (classes) element.setAttribute('class', classes);
  for (const [name, value] of Object.entries(props)) {
    if (value === false || value === null || value === undefined) continue;
    if (typeof value === 'function') element.addEventListener(name, value);
    else element.setAttribute(name, value === true ? '' : value);
  }
  element.append(...children.flat(Infinity).filter((child) => child || child === 0));
  return element;
}

const reduced = matchMedia('(prefers-reduced-motion: reduce)');
/** Whether the person asked for less motion. */
export const still = () => reduced.matches;
/** @param {number} seconds @returns {Promise<void>} After that long. */
export const wait = (seconds) => new Promise((done) => setTimeout(done, seconds * 1000));
