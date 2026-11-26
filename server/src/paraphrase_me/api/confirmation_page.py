from fastapi import APIRouter
from fastapi.responses import HTMLResponse

router = APIRouter(tags=["authentication"])

_VERIFY_PAGE = "verify-email"
_RESET_PAGE = "reset-password"


@router.get(f"/{_VERIFY_PAGE}", response_class=HTMLResponse)
def verify_email_page() -> HTMLResponse:
    return HTMLResponse(
        content=_render_page(
            page_title="Verify your WriTool email",
            heading="Verify your email",
            description="Confirm this address for your WriTool account.",
            button_label="Verify email",
            endpoint="/api/v1/auth/verify-email",
            include_password=False,
            success_message="Your email is verified. You can return to WriTool.",
        ),
        headers=_security_headers(),
    )


@router.get(f"/{_RESET_PAGE}", response_class=HTMLResponse)
def reset_password_page() -> HTMLResponse:
    return HTMLResponse(
        content=_render_page(
            page_title="Reset your WriTool password",
            heading="Reset your password",
            description="Choose a new password for your WriTool account.",
            button_label="Reset password",
            endpoint="/api/v1/auth/reset-password",
            include_password=True,
            success_message="Your password is reset. You can return to WriTool.",
        ),
        headers=_security_headers(),
    )


def _security_headers() -> dict[str, str]:
    return {
        "Referrer-Policy": "no-referrer",
        "Content-Security-Policy": (
            "default-src 'self'; script-src 'unsafe-inline'; "
            "style-src 'unsafe-inline'; connect-src 'self'; form-action 'self'"
        ),
    }


def _render_page(
    page_title: str,
    heading: str,
    description: str,
    button_label: str,
    endpoint: str,
    include_password: bool,
    success_message: str,
) -> str:
    password_field = (
        '<label for="password">New password</label>'
        '<input id="password" type="password" minlength="8" maxlength="128" required>'
        if include_password
        else ""
    )
    password_line = "form.get('password') || ''" if include_password else "undefined"
    body = (
        "{ token: form.get('token') || ''"
        + (f", password: {password_line}" if include_password else "")
        + " }"
    )
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="referrer" content="no-referrer">
  <title>{page_title}</title>
  <style>
    body {{ font-family: Arial, sans-serif; line-height: 1.5; margin: 0; padding: 32px; }}
    main {{ max-width: 520px; margin: 0 auto; }}
    label {{ display: block; margin-top: 16px; }}
    input[type=password] {{ width: 100%; padding: 8px; box-sizing: border-box; }}
    button {{ margin-top: 16px; padding: 10px 16px; }}
    p[role=status] {{ margin-top: 16px; }}
  </style>
</head>
<body>
  <main>
    <h1>{heading}</h1>
    <p>{description}</p>
    <form id="account-form">
      <input id="token" type="hidden">
      {password_field}
      <button type="submit">{button_label}</button>
    </form>
    <p id="result" role="status"></p>
  </main>
  <script>
    const fragment = new URLSearchParams(window.location.hash.slice(1));
    document.getElementById('token').value = fragment.get('token') || '';

    document.getElementById('account-form').addEventListener('submit', async (event) => {{
      event.preventDefault();
      const result = document.getElementById('result');
      const button = event.submitter;
      const form = new FormData(event.target);
      if (!form.get('token')) {{
        result.textContent = 'This link is invalid.';
        return;
      }}
      button.disabled = true;
      result.textContent = 'Please wait...';
      try {{
        const response = await fetch('{endpoint}', {{
          method: 'POST',
          headers: {{ 'Content-Type': 'application/json' }},
          body: JSON.stringify({body})
        }});
        if (response.ok) {{
          result.textContent = '{success_message}';
        }} else {{
          result.textContent = 'This link is invalid or has expired.';
        }}
      }} catch (_) {{
        result.textContent = 'We could not complete this request. Please try again.';
      }} finally {{
        button.disabled = false;
      }}
    }});
  </script>
</body>
</html>"""
