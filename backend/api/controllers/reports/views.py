import os
from django.http import HttpResponse
from rest_framework import status
from rest_framework.decorators import api_view
from rest_framework.response import Response

from database.serializers import ReportExecutionSerializer, ScheduledReportSerializer

from . import services


@api_view(["GET", "POST"])
def report_list(request):
    if request.method == "GET":
        reports = services.list_user_reports(request.user)
        return Response(ScheduledReportSerializer(reports, many=True).data)

    serializer = ScheduledReportSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    report = services.create_report(request.user, serializer.validated_data)
    return Response(ScheduledReportSerializer(report).data, status=status.HTTP_201_CREATED)


@api_view(["POST"])
def report_from_answer(request, message_id):
    """Schedule a chat answer (its validated query) as a report."""
    serializer = ScheduledReportSerializer(data=request.data, partial=True)
    serializer.is_valid(raise_exception=True)
    data = {k: v for k, v in serializer.validated_data.items() if k not in ("query", "connection_id")}
    report = services.create_report_from_answer(request.user, message_id, data)
    return Response(ScheduledReportSerializer(report).data, status=status.HTTP_201_CREATED)


@api_view(["GET", "PUT", "PATCH", "DELETE"])
def report_detail(request, report_id):
    report = services.get_user_report(request.user, report_id)

    if request.method == "GET":
        return Response(ScheduledReportSerializer(report).data)
    if request.method == "DELETE":
        services.delete_report(report)
        return Response(status=status.HTTP_204_NO_CONTENT)

    partial = request.method == "PATCH"
    serializer = ScheduledReportSerializer(report, data=request.data, partial=partial)
    serializer.is_valid(raise_exception=True)
    updated = services.update_report(report, serializer.validated_data)
    return Response(ScheduledReportSerializer(updated).data)


@api_view(["POST"])
def report_run(request, report_id):
    """Run a report immediately."""
    report = services.get_user_report(request.user, report_id)
    execution = services.run_report(report)
    return Response(ReportExecutionSerializer(execution).data)


@api_view(["POST"])
def report_toggle(request, report_id):
    """Pause or resume a report."""
    report = services.get_user_report(request.user, report_id)
    updated = services.toggle_report(report)
    return Response(ScheduledReportSerializer(updated).data)


@api_view(["GET"])
def execution_list(request):
    """List execution history across reports or for a specific report."""
    report_id = request.query_params.get("report_id")
    executions = services.list_report_executions(request.user, report_id)
    return Response(ReportExecutionSerializer(executions, many=True).data)


@api_view(["GET"])
def execution_download(request, execution_id):
    """Download the generated report file."""
    execution = services.get_report_execution(request.user, execution_id)
    data = services.read_execution_file(execution)

    ext = os.path.splitext(execution.file_name)[1].lower().lstrip(".")
    content_type = services.CONTENT_TYPES.get(ext, "application/octet-stream")

    response = HttpResponse(data, content_type=content_type)
    response["Content-Disposition"] = f'attachment; filename="{execution.file_name}"'
    response["Access-Control-Expose-Headers"] = "Content-Disposition"
    return response


@api_view(["POST"])
def execution_retry(request, execution_id):
    """Retry a failed execution."""
    execution = services.get_report_execution(request.user, execution_id)
    new_execution = services.run_report(execution.report)
    return Response(ReportExecutionSerializer(new_execution).data)
