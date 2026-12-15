from zoneinfo import ZoneInfo

from rest_framework import serializers

from database.models import ReportExecution, ScheduledReport


class ScheduledReportSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    name = serializers.CharField(required=False, max_length=150)
    query = serializers.CharField(required=False)
    connection_id = serializers.CharField(required=False, allow_null=True, allow_blank=True)
    title = serializers.CharField(source="name", required=False)
    prompt = serializers.CharField(source="query", required=False)
    delivery_time = serializers.CharField(source="execution_time", required=False)
    format = serializers.CharField(source="output_format", required=False)

    class Meta:
        model = ScheduledReport
        fields = [
            "_id",
            "name",
            "title",
            "connection_id",
            "connection_name",
            "db_type",
            "query",
            "prompt",
            "frequency",
            "execution_time",
            "delivery_time",
            "timezone",
            "output_format",
            "format",
            "is_enabled",
            "last_run_at",
            "next_run_at",
            "last_run_status",
            "created_at",
            "updated_at",
        ]
        read_only_fields = [
            "connection_name", "db_type", "created_at", "updated_at", "last_run_at", "next_run_at", "last_run_status",
        ]

    def to_internal_value(self, data):
        data = dict(data)
        if "title" in data and "name" not in data:
            data["name"] = data["title"]
        if "prompt" in data and "query" not in data:
            data["query"] = data["prompt"]
        if "delivery_time" in data and "execution_time" not in data:
            data["execution_time"] = data["delivery_time"]
        if "format" in data and "output_format" not in data:
            data["output_format"] = data["format"]
        return super().to_internal_value(data)

    def validate(self, attrs):
        if self.instance is None and not self.partial:  # on full creation
            if not attrs.get("name"):
                raise serializers.ValidationError({"name": "Report title is required."})
            if not attrs.get("query"):
                raise serializers.ValidationError({"query": "Prompt or query is required."})
        return attrs

    def to_representation(self, instance):
        ret = super().to_representation(instance)
        ret["title"] = ret.get("name", "")
        ret["prompt"] = ret.get("query", "")
        ret["delivery_time"] = ret.get("execution_time", "09:00")
        ret["format"] = ret.get("output_format", "csv")
        return ret

    def validate_execution_time(self, value):
        from api.controllers.reports.services import parse_time

        try:
            hour, minute = parse_time(value)
        except ValueError:
            raise serializers.ValidationError("Use 24-hour HH:MM, for example 09:00 or 17:30.") from None
        return f"{hour:02d}:{minute:02d}"

    def validate_timezone(self, value):
        try:
            ZoneInfo(value)
        except (KeyError, ValueError):
            raise serializers.ValidationError("Unknown time zone. Use a name like Asia/Karachi.") from None
        return value


class ReportExecutionSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    report_id = serializers.CharField(read_only=True)
    report_name = serializers.CharField(source="report.name", read_only=True)

    class Meta:
        model = ReportExecution
        fields = [
            "_id",
            "report_id",
            "report_name",
            "status",
            "row_count",
            "result_summary",
            "file_name",
            "file_size_bytes",
            "error_message",
            "duration_ms",
            "started_at",
            "completed_at",
        ]
        read_only_fields = fields
