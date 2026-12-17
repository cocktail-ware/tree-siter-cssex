/** CSSEx extensions to tree-sitter-css (vendored under the MIT license). */
const css = require('./vendor/tree-sitter-css/grammar');

module.exports = grammar(css, {
  name: 'cssex',
  conflicts: $ => [[$._selector, $._value], [$._query, $._value]],

  externals: ($, original) => original.concat([
    $.assign_body,
    $.function_body,
    $.eex_body,
    $._declaration_end,
    $._function_end,
  ]),

  rules: {
    _top_level_item: ($, original) => choice(original, $._cssex_item, ';'),
    _block_item: ($, original) => choice(original, $._cssex_item, ';'),
    _cssex_item: $ => choice(
      $.variable_declaration,
      $.assign_declaration,
      $.include_statement,
      $.expandable_statement,
      $.apply_statement,
      $.function_declaration,
      $.function_call,
      $.eex_block,
    ),
    variable_declaration: $ => seq(
      field('scope', choice('$!', '$?', '$()', '$*!', '$*?', '$*()')),
      field('name', $.variable_name),
      repeat($._value),
      ';',
    ),
    variable_name: _ => /[a-zA-Z_][a-zA-Z0-9_-]*/,
    assign_declaration: $ => seq(
      field('scope', choice('@!', '@?', '@()')),
      field('name', $.variable_name),
      optional(field('body', $.assign_body)),
      alias($._declaration_end, ';'),
    ),
    interpolation: $ => seq('<$', field('name', $.variable_name), '$>'),
    variable_reference: $ => seq('$::', field('name', $.variable_name)),
    assign_reference: $ => seq('@::', field('name', $.variable_name)),
    include_statement: $ => seq('@include', field('path', $.include_path), ';'),
    include_path: $ => choice($.string_value, /[^\s;"']+/),
    expandable_statement: $ => seq('@expandable', field('selector', $.class_selector), $.block),
    apply_statement: $ => seq('@apply', repeat1($.expandable_reference), ';'),
    expandable_reference: $ => seq(optional(choice('!', '?')), field('name', $.variable_name)),
    function_declaration: $ => seq(
      '@fn', field('name', $.function_name), $.parameters, '->',
      optional(field('body', $.function_body)), alias($._function_end, 'end;'),
    ),
    function_name: _ => /[a-zA-Z_][a-zA-Z0-9_!?]*/,
    parameters: $ => seq('(', optional(seq($.parameter, repeat(seq(',', $.parameter)))), ')'),
    parameter: _ => /[a-zA-Z_][a-zA-Z0-9_]*/,
    function_call: $ => seq('@fn::', field('name', $.function_name), $.cssex_arguments),
    // The final context argument is CSSEx source, including declarations and blocks.
    cssex_arguments: $ => seq('(', repeat(choice(
      $._value, ',', ';', ':', $.block, '&', '.', '#', '>', '~', '=', '!', '?',
    )), ')'),
    eex_block: $ => seq(choice('<%=', '<%'), optional(field('body', $.eex_body)), '%>'),

    _value: ($, original) => choice(original, $.interpolation, $.variable_reference,
      $.assign_reference, $.function_call, $.eex_block),
    _selector: ($, original) => choice(original, $.interpolation,
      $.variable_reference, $.interpolated_selector, $.concatenated_selector),
    interpolated_selector: $ => prec(2, seq(optional($._selector), $.interpolation)),
    concatenated_selector: $ => prec(2, seq($._selector, '&')),
    selectors: $ => seq(
      $._selector, optional(choice('>', '+', '~')),
      repeat(seq(',', $._selector, optional(choice('>', '+', '~')))),
    ),
    class_name: $ => prec.right(repeat1(choice($.identifier, $.escape_sequence, $.interpolation, $.variable_reference))),
    _query: ($, original) => choice(original, $.interpolation, $.variable_reference),
    // CSSEx nested media queries may start with a conjunction.
    media_statement: $ => seq('@media', optional(choice('and', 'or')),
      $._query, repeat(seq(',', $._query)), $.block),
    // Exclude CSSEx token starts so they remain visible inside adjacent values.
    plain_value: _ => token(seq(
      repeat(choice(/[-_]/, /\/[^*\s,;!{}()\[\]<$@]/)),
      /[a-zA-Z]/,
      repeat(choice(/[^/\s,;!{}()\[\]<$@]/, /\/[^*\s,;!{}()\[\]<$@]/)),
    )),
    string_value: $ => choice(
      seq("'", repeat(choice(alias(/[^\\'\n<]+/, $.string_content),
        $.escape_sequence, $.interpolation, '<')), "'"),
      seq('"', repeat(choice(alias(/[^\\"\n<]+/, $.string_content),
        $.escape_sequence, $.interpolation, '<')), '"'),
    ),
  },
});
