# ---------- Patch baseline: which updates are approved ----------
resource "aws_ssm_patch_baseline" "linux" {
  name             = "lakeview-al2023"
  description      = "Security patches, critical and important, approved 7 days after release."
  operating_system = "AMAZON_LINUX_2023"

  approval_rule {
    approve_after_days = 7 # time to catch a bad patch before it reaches us
    compliance_level   = "CRITICAL"

    patch_filter {
      key    = "CLASSIFICATION"
      values = ["Security"]
    }

    patch_filter {
      key    = "SEVERITY"
      values = ["Critical", "Important"]
    }
  }
}

resource "aws_ssm_patch_group" "linux" {
  baseline_id = aws_ssm_patch_baseline.linux.id
  patch_group = var.patch_group
}

# ---------- Daily scan: report what's missing without changing anything ----------
resource "aws_ssm_association" "scan" {
  name                = "AWS-RunPatchBaseline"
  association_name    = "lakeview-daily-patch-scan"
  schedule_expression = "rate(1 day)"

  parameters = {
    Operation = "Scan"
  }

  targets {
    key    = "tag:PatchGroup"
    values = [var.patch_group]
  }
}

# ---------- Weekly install, one server at a time ----------
resource "aws_ssm_maintenance_window" "weekly" {
  name              = "lakeview-weekly-patching"
  schedule          = var.maintenance_window_schedule
  schedule_timezone = "America/Chicago"
  duration          = 2
  cutoff            = 1 # stop starting new work 1 hour before the window closes
}

resource "aws_ssm_maintenance_window_target" "linux" {
  window_id     = aws_ssm_maintenance_window.weekly.id
  name          = "lakeview-linux"
  resource_type = "INSTANCE"

  targets {
    key    = "tag:PatchGroup"
    values = [var.patch_group]
  }
}

resource "aws_ssm_maintenance_window_task" "install" {
  window_id       = aws_ssm_maintenance_window.weekly.id
  name            = "install-patches"
  task_type       = "RUN_COMMAND"
  task_arn        = "AWS-RunPatchBaseline"
  priority        = 1
  max_concurrency = "1" # rolling: one server patched and rebooted at a time
  max_errors      = "1" # stop if a server fails, before it spreads

  targets {
    key    = "WindowTargetIds"
    values = [aws_ssm_maintenance_window_target.linux.id]
  }

  task_invocation_parameters {
    run_command_parameters {
      parameter {
        name   = "Operation"
        values = ["Install"]
      }
      parameter {
        name   = "RebootOption"
        values = ["RebootIfNeeded"]
      }
    }
  }
}

# ---------- Windows: its own baseline and patch group, same maintenance window ----------
resource "aws_ssm_patch_baseline" "windows" {
  name             = "lakeview-windows-2022"
  description      = "Critical and security updates, approved 7 days after release."
  operating_system = "WINDOWS"

  approval_rule {
    approve_after_days = 7
    compliance_level   = "CRITICAL"

    patch_filter {
      key    = "CLASSIFICATION"
      values = ["CriticalUpdates", "SecurityUpdates"]
    }

    patch_filter {
      key    = "MSRC_SEVERITY"
      values = ["Critical", "Important"]
    }
  }
}

resource "aws_ssm_patch_group" "windows" {
  baseline_id = aws_ssm_patch_baseline.windows.id
  patch_group = var.windows_patch_group
}

resource "aws_ssm_association" "scan_windows" {
  name                = "AWS-RunPatchBaseline"
  association_name    = "lakeview-daily-patch-scan-windows"
  schedule_expression = "rate(1 day)"
  parameters = {
    Operation = "Scan"
  }
  targets {
    key    = "tag:PatchGroup"
    values = [var.windows_patch_group]
  }
}

resource "aws_ssm_maintenance_window_target" "windows" {
  window_id     = aws_ssm_maintenance_window.weekly.id
  name          = "lakeview-windows"
  resource_type = "INSTANCE"
  targets {
    key    = "tag:PatchGroup"
    values = [var.windows_patch_group]
  }
}

resource "aws_ssm_maintenance_window_task" "install_windows" {
  window_id       = aws_ssm_maintenance_window.weekly.id
  name            = "install-patches-windows"
  task_type       = "RUN_COMMAND"
  task_arn        = "AWS-RunPatchBaseline"
  priority        = 2 # after Linux
  max_concurrency = "1"
  max_errors      = "1"

  targets {
    key    = "WindowTargetIds"
    values = [aws_ssm_maintenance_window_target.windows.id]
  }

  task_invocation_parameters {
    run_command_parameters {
      parameter {
        name   = "Operation"
        values = ["Install"]
      }
      parameter {
        name   = "RebootOption"
        values = ["RebootIfNeeded"]
      }
    }
  }
}
