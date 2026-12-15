from rest_framework import status
from rest_framework.decorators import api_view, parser_classes
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response

from api.errors import AppError
from database.serializers import DatabaseConnectionSerializer

from . import services
from .security import get_client_ip


@api_view(["GET", "POST"])
def connection_list(request):
    if request.method == "GET":
        connections = services.list_user_connections(request.user)
        return Response(DatabaseConnectionSerializer(connections, many=True).data)

    serializer = DatabaseConnectionSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    connection = services.create_connection(
        request.user, serializer.validated_data, ip_address=get_client_ip(request)
    )
    return Response(DatabaseConnectionSerializer(connection).data, status=status.HTTP_201_CREATED)


@api_view(["POST"])
@parser_classes([MultiPartParser])
def upload_file(request):
    """Add a CSV or Excel file as a queryable data source (stored encrypted)."""
    upload = request.FILES.get("file")
    if upload is None:
        raise AppError("Choose a CSV or Excel file to upload.")
    connection, tables = services.create_file_connection(
        request.user,
        request.data.get("name", "").strip(),
        upload.name,
        upload.read(),
        ip_address=get_client_ip(request),
    )
    return Response(
        {"connection": DatabaseConnectionSerializer(connection).data, "tables": tables},
        status=status.HTTP_201_CREATED,
    )


@api_view(["GET", "PUT", "PATCH", "DELETE"])
def connection_detail(request, connection_id):
    need = "use" if request.method == "GET" else "manage"
    connection = services.get_user_connection(request.user, connection_id, need=need)

    if request.method == "GET":
        return Response(DatabaseConnectionSerializer(connection).data)
    if request.method == "DELETE":
        services.delete_connection(connection, ip_address=get_client_ip(request))
        return Response(status=status.HTTP_204_NO_CONTENT)

    partial = request.method == "PATCH"
    serializer = DatabaseConnectionSerializer(connection, data=request.data, partial=partial)
    serializer.is_valid(raise_exception=True)
    connection = services.update_connection(
        connection, serializer.validated_data, ip_address=get_client_ip(request)
    )
    return Response(DatabaseConnectionSerializer(connection).data)



@api_view(["POST"])
def test_new_connection(request):
    """Test credentials before saving them."""
    serializer = DatabaseConnectionSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    data = serializer.validated_data
    config = services.build_config(
        data,
        password=data.get("password", ""),
        ssh_password=data.get("ssh_password", ""),
        ssh_key=data.get("ssh_private_key", ""),
    )
    ok, message = services.test_config(config)
    return Response({"ok": ok, "message": message})


@api_view(["POST"])
def test_connection(request, connection_id):
    connection = services.get_user_connection(request.user, connection_id)
    ok, message = services.test_saved_connection(connection)
    return Response({"ok": ok, "message": message, "connection": DatabaseConnectionSerializer(connection).data})


@api_view(["GET"])
def connection_databases(request, connection_id):
    connection = services.get_user_connection(request.user, connection_id, need="manage")
    return Response({"databases": services.list_databases(connection)})


@api_view(["GET"])
def connection_schema(request, connection_id):
    connection = services.get_user_connection(request.user, connection_id)
    return Response(services.describe_schema(connection))
