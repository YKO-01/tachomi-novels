// Dart port of app.shosetsu.lib.Filter (kotlin-lib).
//
// Filters only describe the UI. The values the user picks are passed to a
// source as a `Map<int, Object?>` keyed by [Filter.id], exactly like Shosetsu.
// Use [defaultFilterValues] to build the initial map.

/// Reserved filter id for the search query.
const int kQueryIndex = 0;

/// Reserved filter id for the page number.
const int kPageIndex = 1;

sealed class Filter {
  const Filter(this.id, this.name);

  /// Unique id; -1 for UI-only filters (header, separator, groups).
  final int id;
  final String name;
}

/// Section title.
class HeaderFilter extends Filter {
  const HeaderFilter(String name) : super(-1, name);
}

/// Visual divider.
class SeparatorFilter extends Filter {
  const SeparatorFilter() : super(-1, '');
}

/// Free-text input. Value: `String`.
class TextFilter extends Filter {
  const TextFilter(super.id, super.name, {this.defaultValue = ''});
  final String defaultValue;
}

/// Password input. Value: `String`.
class PasswordFilter extends Filter {
  const PasswordFilter(super.id, super.name, {this.defaultValue = ''});
  final String defaultValue;
}

/// On/off switch. Value: `bool`.
class SwitchFilter extends Filter {
  const SwitchFilter(super.id, super.name, {this.defaultValue = false});
  final bool defaultValue;
}

/// Checkbox. Value: `bool`.
class CheckboxFilter extends Filter {
  const CheckboxFilter(super.id, super.name, {this.defaultValue = false});
  final bool defaultValue;
}

/// Three-state checkbox. Value: `int` ([ignored], [include], [exclude]).
class TriStateFilter extends Filter {
  const TriStateFilter(super.id, super.name, {this.defaultValue = ignored});
  static const int ignored = 0;
  static const int include = 1;
  static const int exclude = 2;
  final int defaultValue;
}

/// Choice from a list. Value: `int` (index into [choices]).
class DropdownFilter extends Filter {
  const DropdownFilter(super.id, super.name, this.choices,
      {this.defaultValue = 0});
  final List<String> choices;
  final int defaultValue;
}

/// Choice from a list shown as radio buttons. Value: `int`.
class RadioGroupFilter extends Filter {
  const RadioGroupFilter(super.id, super.name, this.choices,
      {this.defaultValue = 0});
  final List<String> choices;
  final int defaultValue;
}

/// Collapsible list of heterogeneous filters.
class FilterList extends Filter {
  const FilterList(String name, this.filters) : super(-1, name);
  final List<Filter> filters;
}

/// Collapsible list of filters of the same kind (e.g. genre checkboxes).
class FilterGroup extends Filter {
  const FilterGroup(String name, this.filters) : super(-1, name);
  final List<Filter> filters;
}

/// Builds the default value map (flattening groups/lists) for [filters].
Map<int, Object?> defaultFilterValues(List<Filter> filters) {
  final out = <int, Object?>{};
  void walk(List<Filter> list) {
    for (final f in list) {
      switch (f) {
        case HeaderFilter() || SeparatorFilter():
          break;
        case TextFilter(:final defaultValue):
          out[f.id] = defaultValue;
        case PasswordFilter(:final defaultValue):
          out[f.id] = defaultValue;
        case SwitchFilter(:final defaultValue):
          out[f.id] = defaultValue;
        case CheckboxFilter(:final defaultValue):
          out[f.id] = defaultValue;
        case TriStateFilter(:final defaultValue):
          out[f.id] = defaultValue;
        case DropdownFilter(:final defaultValue):
          out[f.id] = defaultValue;
        case RadioGroupFilter(:final defaultValue):
          out[f.id] = defaultValue;
        case FilterList(:final filters):
          walk(filters);
        case FilterGroup(:final filters):
          walk(filters);
      }
    }
  }

  walk(filters);
  return out;
}
