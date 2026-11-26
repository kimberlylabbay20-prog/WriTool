import smtplib
from dataclasses import dataclass
from email.message import EmailMessage
from pathlib import Path
from uuid import uuid4

from paraphrase_me.core.config import Settings


class EmailDeliveryError(Exception):
    pass


@dataclass(frozen=True)
class OutboundEmail:
    recipient: str
    subject: str
    text_body: str
    html_body: str | None = None


class EmailSender:
    def send(self, message: OutboundEmail) -> None:
        raise NotImplementedError


class SmtpEmailSender(EmailSender):
    def __init__(
        self,
        host: str,
        port: int,
        from_email: str,
        username: str = "",
        password: str = "",
        use_tls: bool = True,
        use_ssl: bool = False,
        timeout: float = 10.0,
    ) -> None:
        self._host = host
        self._port = port
        self._from_email = from_email
        self._username = username
        self._password = password
        self._use_tls = use_tls
        self._use_ssl = use_ssl
        self._timeout = timeout

    def send(self, message: OutboundEmail) -> None:
        email = _build_email(message, self._from_email)
        try:
            client = (
                smtplib.SMTP_SSL(self._host, self._port, timeout=self._timeout)
                if self._use_ssl
                else smtplib.SMTP(self._host, self._port, timeout=self._timeout)
            )
            with client:
                if self._use_tls and not self._use_ssl:
                    client.starttls()
                if self._username:
                    client.login(self._username, self._password)
                client.send_message(email)
        except Exception as exc:
            raise EmailDeliveryError("The account email could not be delivered.") from exc


class FileEmailSender(EmailSender):
    def __init__(self, directory: str, from_email: str) -> None:
        self._directory = Path(directory)
        self._from_email = from_email

    def send(self, message: OutboundEmail) -> None:
        try:
            self._directory.mkdir(parents=True, exist_ok=True)
            target = self._directory / f"{uuid4().hex}.eml"
            target.write_bytes(_build_email(message, self._from_email).as_bytes())
        except Exception as exc:
            raise EmailDeliveryError("The account email could not be stored.") from exc


def build_email_sender(settings: Settings) -> EmailSender:
    if settings.email_backend == "file":
        return FileEmailSender(settings.email_file_dir, settings.smtp_from_email)
    return SmtpEmailSender(
        host=settings.smtp_host,
        port=settings.smtp_port,
        from_email=settings.smtp_from_email,
        username=settings.smtp_username,
        password=settings.smtp_password,
        use_tls=settings.smtp_use_tls,
        use_ssl=settings.smtp_use_ssl,
        timeout=settings.smtp_timeout_seconds,
    )


def verification_email(recipient: str, verify_url: str) -> OutboundEmail:
    return _account_email(
        recipient=recipient,
        subject="Verify your WriTool email",
        intro="Confirm the email address on your WriTool account.",
        action_label="Verify email",
        url=verify_url,
        note="If you did not create this account, you can ignore this message.",
    )


def password_reset_email(recipient: str, reset_url: str) -> OutboundEmail:
    return _account_email(
        recipient=recipient,
        subject="Reset your WriTool password",
        intro="Someone requested a password reset for your WriTool account.",
        action_label="Reset password",
        url=reset_url,
        note="If you did not request this, you can ignore this message. The link expires soon and can only be used once.",
    )


def _account_email(
    recipient: str,
    subject: str,
    intro: str,
    action_label: str,
    url: str,
    note: str,
) -> OutboundEmail:
    text_body = (
        f"Hello,\n\n{intro}\n\n[{action_label}]\n{url}\n\n{note}\n\n"
        "Regards,\nWriTool Security\n"
    )
    html_body = (
        "<!doctype html><html><body style=\"font-family:Arial,sans-serif;line-height:1.5;\">"
        f"<p>Hello,</p><p>{intro}</p>"
        f'<p><a href="{_escape(url)}" '
        'style="background:#2563eb;color:#ffffff;padding:10px 16px;text-decoration:none;">'
        f"{action_label}</a></p>"
        f"<p>{note}</p><p>Regards,<br>WriTool Security</p>"
        "</body></html>"
    )
    return OutboundEmail(
        recipient=recipient,
        subject=subject,
        text_body=text_body,
        html_body=html_body,
    )


def _build_email(message: OutboundEmail, from_email: str) -> EmailMessage:
    email = EmailMessage()
    email["Subject"] = message.subject
    email["From"] = from_email
    email["To"] = message.recipient
    email.set_content(message.text_body)
    if message.html_body:
        email.add_alternative(message.html_body, subtype="html")
    return email


def _escape(value: str) -> str:
    return (
        value.replace("&", "&amp;")
        .replace('"', "&quot;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
    )
