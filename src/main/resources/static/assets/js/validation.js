export function validateRequiredFields(form) {
    let valid = true;

    // Remove old error messages
    form.querySelectorAll(".field-error").forEach(error => error.remove());

    form.querySelectorAll("[required]").forEach(field => {

        field.classList.remove("input-error");

        let value;

        if (field.type === "checkbox") {
            value = field.checked;
        } else {
            value = (field.value || "").trim();
        }

        if (!value) {

            valid = false;

            field.classList.add("input-error");

            // Get label text dynamically
            const label = form.querySelector(`label[for="${field.id}"]`);
            const fieldName = label
                ? label.textContent.trim().replace(/\*$/, "")
                : "This field";

            const error = document.createElement("div");
            error.className = "field-error";
            error.textContent = `${fieldName} is required.`;

            field.parentNode.appendChild(error);
        }
    });

    if (!valid) {
        form.querySelector(".input-error")?.focus();
    }

    return valid;
}

function clearFieldError(field) {

    field.classList.remove("input-error");

    const error = field.parentNode.querySelector(".field-error");

    if (error) {
        error.remove();
    }
}

// Textbox, textarea, number, etc.
document.addEventListener("input", function (event) {

    const field = event.target;

    if (!field.matches("[required]")) {
        return;
    }

    let value;

    if (field.type === "checkbox") {
        value = field.checked;
    } else {
        value = (field.value || "").trim();
    }

    if (value) {
        clearFieldError(field);
    }
});

// Select, checkbox
document.addEventListener("change", function (event) {

    const field = event.target;

    if (!field.matches("[required]")) {
        return;
    }

    let value;

    if (field.type === "checkbox") {
        value = field.checked;
    } else {
        value = (field.value || "").trim();
    }

    if (value) {
        clearFieldError(field);
    }
});