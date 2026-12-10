from django.urls import path

from . import api
from .views import ExportCSVView

urlpatterns = [
    path('api/health', api.HealthView.as_view()),
    path('api/auth/login', api.LoginView.as_view()),
    path('api/auth/register', api.RegisterView.as_view()),
    path('api/auth/logout', api.LogoutView.as_view()),
    path('api/auth/profile', api.ProfileView.as_view()),
    path('api/auth/password', api.PasswordView.as_view()),
    path('api/status', api.StatusView.as_view()),
    path('api/nodes', api.NodeListView.as_view()),
    path('api/nodes/<str:node_id>', api.NodeDetailView.as_view()),
    path('api/nodes/<str:node_id>/r0', api.NodeR0View.as_view()),
    path('api/nodes/<str:node_id>/readings', api.NodeReadingsView.as_view()),
    path('api/notifications', api.NotificationsView.as_view()),
    path('api/reports', api.ReportListView.as_view()),
    path('api/reports/<int:pk>', api.ReportDetailView.as_view()),
    path('api/accounts', api.AccountListView.as_view()),
    path('api/accounts/<str:username>', api.AccountDetailView.as_view()),
    path('api/sus', api.SusListView.as_view()),
    path('api/sus/<int:pk>', api.SusDetailView.as_view()),
    path('api/export', ExportCSVView.as_view(), name='api_export'),
]
