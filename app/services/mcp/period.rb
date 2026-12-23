# A time range the MCP tools report on: a named period (today, last_7_days…) or from/to times.
# Days start at midnight in the account's reporting time zone (UTC when it has none).
class Mcp::Period
  NAMES = %w[today yesterday last_24_hours last_7_days last_30_days].freeze
  MAX_LENGTH = 92.days

  # Describes the period arguments for a tool's input schema.
  def self.schema_properties(default:)
    {
      period: { type: 'string', enum: NAMES, description: "Default #{default}. Ignored when from is given." },
      from: { type: 'string', format: 'date-time', description: 'Start (ISO 8601), instead of period.' },
      to: { type: 'string', format: 'date-time', description: 'End (ISO 8601). Default now.' }
    }
  end

  attr_reader :range, :time_zone

  # Raises Mcp::Tools::BaseTool::InvalidArguments for a period it can't read.
  def initialize(account:, arguments:, default:)
    @time_zone = ActiveSupport::TimeZone[account.reporting_timezone.presence || 'UTC']
    @range = arguments['from'] ? explicit_range(arguments['from'], arguments['to']) : named_range(arguments['period'] || default)
  end

  def to_h
    { from: range.begin.iso8601, to: range.end.iso8601, time_zone: time_zone.tzinfo.name }
  end

  private

  def named_range(name)
    now = time_zone.now
    case name
    when 'today' then now.beginning_of_day..now
    when 'yesterday' then (now - 1.day).all_day
    when 'last_24_hours' then (now - 24.hours)..now
    when 'last_7_days' then (now - 7.days)..now
    when 'last_30_days' then (now - 30.days)..now
    else invalid("period must be one of: #{NAMES.join(', ')}")
    end
  end

  def explicit_range(from, to)
    start_time = parse_time(from, 'from')
    end_time = to ? parse_time(to, 'to') : time_zone.now
    invalid('from must be before to') unless start_time < end_time
    invalid("The period can be at most #{MAX_LENGTH.in_days.to_i} days") if end_time - start_time > MAX_LENGTH

    start_time..end_time
  end

  def parse_time(value, name)
    time = value.is_a?(String) ? time_zone.iso8601(value) : nil
    time || invalid("#{name} must be an ISO 8601 time")
  rescue ArgumentError
    invalid("#{name} must be an ISO 8601 time")
  end

  def invalid(message)
    raise Mcp::Tools::BaseTool::InvalidArguments, message
  end
end
