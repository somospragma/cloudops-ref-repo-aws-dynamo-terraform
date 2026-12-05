# Funcionalidad nueva: timeouts opcionales del aws_dynamodb_table.
# Sin credenciales ni acceso a AWS: terraform init -backend=false && terraform test

mock_provider "aws" {
  alias = "project"
}

variables {
  client      = "acme"
  project     = "demo"
  environment = "dev"
  application = "app"
}

run "timeouts_completos" {
  command = plan

  providers = { aws.project = aws.project }

  variables {
    dynamo_config = {
      orders = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "orders"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts = {
          create = "60m"
          update = "1h30m"
          delete = "45m"
        }
      }
    }
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].timeouts.create == "60m" && aws_dynamodb_table.dynamo_table["orders"].timeouts.update == "1h30m" && aws_dynamodb_table.dynamo_table["orders"].timeouts.delete == "45m"
    error_message = "Los timeouts declarados no se aplicaron a la tabla."
  }
}

run "timeouts_parciales" {
  command = plan

  providers = { aws.project = aws.project }

  variables {
    dynamo_config = {
      orders = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "orders"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts               = { create = "2h" }
      }
    }
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].timeouts.create == "2h" && aws_dynamodb_table.dynamo_table["orders"].timeouts.update == null && aws_dynamodb_table.dynamo_table["orders"].timeouts.delete == null
    error_message = "Con solo create, update y delete deben quedar sin definir."
  }
}

# Un objeto timeouts con todos los valores en null (o vacío) no debe generar bloque:
# mismo plan que no declarar timeouts.
run "timeouts_vacio_no_genera_bloque" {
  command = plan

  providers = { aws.project = aws.project }

  variables {
    dynamo_config = {
      empty = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "empty"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts               = {}
      }
      nulls = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "nulls"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts = {
          create = null
          update = null
          delete = null
        }
      }
      none = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "none"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts               = null
      }
    }
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["empty"].timeouts == null && aws_dynamodb_table.dynamo_table["nulls"].timeouts == null && aws_dynamodb_table.dynamo_table["none"].timeouts == null
    error_message = "Sin ningún valor de timeouts no debe generarse el bloque."
  }
}

# Los timeouts son por tabla: una tabla sin ellos no hereda los de otra.
run "timeouts_por_tabla" {
  command = plan

  providers = { aws.project = aws.project }

  variables {
    dynamo_config = {
      big = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "big"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts               = { update = "3h" }
      }
      small = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "small"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
      }
    }
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["big"].timeouts.update == "3h"
    error_message = "La tabla big debe llevar su timeout."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["small"].timeouts == null
    error_message = "La tabla small no debe heredar timeouts."
  }
}

run "duracion_invalida_rechazada" {
  command = plan

  providers = { aws.project = aws.project }

  variables {
    dynamo_config = {
      orders = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "orders"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts               = { create = "sixty minutes" }
      }
    }
  }

  expect_failures = [var.dynamo_config]
}

run "duracion_sin_unidad_rechazada" {
  command = plan

  providers = { aws.project = aws.project }

  variables {
    dynamo_config = {
      orders = {
        billing_mode           = "PAY_PER_REQUEST"
        hash_key               = "id"
        functionality          = "orders"
        attributes             = [{ name = "id", type = "S" }]
        server_side_encryption = { enabled = true }
        timeouts               = { delete = "30" }
      }
    }
  }

  expect_failures = [var.dynamo_config]
}
